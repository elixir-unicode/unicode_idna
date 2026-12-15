defmodule Unicode.IDNA do
  @moduledoc """
  UTS #46 *Unicode IDNA Compatibility Processing*.

  This module implements the algorithms in [UTS #46](https://www.unicode.org/reports/tr46/) §4 (Processing), §4.1 (Validity Criteria) and §4.2 (ToASCII), with Punycode (RFC 3492), the CONTEXTJ rules of RFC 5892 Appendix A, and the RFC 5893 bidi rule.

  The two main entry points, `to_ascii/2` and `to_unicode/2`, accept either:

  * a `t:String.t/0` containing a full domain name (one or more labels separated by an IDNA label separator: `.`, `U+3002`, `U+FF0E`, or `U+FF61`), or

  * a list of `t:String.t/0` labels.

  The return value mirrors the input shape: a string in returns a string out (the labels are rejoined with `.`); a list in returns a list out.

  The default options track *non-transitional* UTS #46 processing with all checks enabled, which matches modern browsers (Chrome, Firefox, Safari).

  `to_unicode/2` returns any valid label in Unicode, including one built to look like another. To show a domain name to a person, use `to_display/2` or `host_to_display/2`, which leave a label that fails the UTS #39 checks of `Unicode.IDNA.Security` in its ASCII form.

  Punycode encoding and decoding are also exposed directly as `Unicode.IDNA.Punycode.encode/1` and `Unicode.IDNA.Punycode.decode/1` for callers needing the raw RFC 3492 primitives without the surrounding UTS #46 processing.

  """

  alias Unicode.BidiClass
  alias Unicode.IDNA.{Bidi, Context, Mapping, Punycode, Security}

  @ace_prefix "xn--"
  @label_separators [".", "。", "．", "｡"]

  @typedoc "An error reason returned by `to_ascii/2` or `to_unicode/2`."
  @type error ::
          :empty_label
          | :disallowed
          | :hyphen_violation
          | :leading_combining_mark
          | :context
          | :bidi
          | :punycode_overflow
          | :punycode_invalid
          | :label_too_long
          | :domain_too_long
          | :invalid_input
          | :invalid_options
          | :invalid_ip_address
          | :invalid_port

  @typedoc """
  Options controlling UTS #46 processing.

  * `:transitional` — default `false`. When `true`, deviation
    code points are mapped to their replacements (the original
    IDNA 2003 behaviour).

  * `:check_hyphens` — default `true`. When `true`, a U-label may
    not begin or end with `-`, nor have `-` in both the third and
    fourth positions. The check is suppressed for ACE labels after
    Punycode decoding.

  * `:check_bidi` — default `true`. When `true`, if the domain
    contains a right-to-left character, every label must satisfy
    the RFC 5893 bidi rule.

  * `:check_joiners` — default `true`. When `true`, labels
    containing ZWJ or ZWNJ must satisfy the CONTEXTJ rules of
    RFC 5892.

  * `:use_std3_ascii_rules` — default `true`. When `true`, ASCII
    characters in a label are restricted to letters, digits and
    hyphen.

  * `:verify_dns_length` — default `true`. When `true`, each label
    must be 1–63 octets and the full domain (less the trailing
    `.`, if any) must be 1–253 octets.

  Each option takes a boolean; any other value makes the call
  return `{:error, :invalid_options}`. Keys not listed here are
  ignored.
  """
  @type options :: [
          transitional: boolean,
          check_hyphens: boolean,
          check_bidi: boolean,
          check_joiners: boolean,
          use_std3_ascii_rules: boolean,
          verify_dns_length: boolean,
          restriction_level: Security.restriction_level(),
          allowed_confusable_scripts: [atom]
        ]

  @default_options [
    transitional: false,
    check_hyphens: true,
    check_bidi: true,
    check_joiners: true,
    use_std3_ascii_rules: true,
    verify_dns_length: true
  ]

  @option_keys Keyword.keys(@default_options)

  @doc false
  @data_dir Path.join(__DIR__, "../../data") |> Path.expand()
  def data_dir do
    @data_dir
  end

  @doc """
  Applies UTS #46 ToASCII to a domain name.

  ### Arguments

  * `domain` is either a `t:String.t/0` containing one or more labels separated by an IDNA label separator (`.`, `U+3002`, `U+FF0E`, `U+FF61`), or a list of `t:String.t/0` labels. Each label may be in Unicode form or in ACE (`xn--…`) form.

  * `options` is a keyword list of UTS #46 options. See the type `t:options/0`.

  ### Options

  * `:transitional` is `true` for transitional processing. The default is `false`.

  * `:check_hyphens` refuses hyphens at the start or end of a label, and at the third and fourth positions. The default is `true`.

  * `:check_bidi` applies the RFC 5893 bidi rule to every label of a domain with a right-to-left character. The default is `true`.

  * `:check_joiners` applies the RFC 5892 CONTEXTJ rules to ZWJ and ZWNJ. The default is `true`.

  * `:use_std3_ascii_rules` limits ASCII in a label to letters, digits and hyphen. The default is `true`.

  * `:verify_dns_length` limits a label to 63 octets and a domain to 253. The default is `true`.

  ### Returns

  * `{:ok, ascii_domain}` on success. The shape mirrors the input: a string in returns a string (labels rejoined with `.`); a list in returns the list of ASCII labels.

  * `{:error, :invalid_input}` if `domain` is neither a string nor a list of strings, or holds a string that is not valid UTF-8.

  * `{:error, :invalid_options}` if `options` is not a keyword list or gives a known option a value that is not a boolean.

  * `{:error, reason}` for a domain that fails UTS #46 processing — see the `t:error/0` type.

  ### Examples

      iex> Unicode.IDNA.to_ascii("bücher.de")
      {:ok, "xn--bcher-kva.de"}

      iex> Unicode.IDNA.to_ascii("中文。中国")
      {:ok, "xn--fiq228c.xn--fiqs8s"}

      iex> Unicode.IDNA.to_ascii(["bücher", "de"])
      {:ok, ["xn--bcher-kva", "de"]}

      iex> Unicode.IDNA.to_ascii("ASCII")
      {:ok, "ascii"}

      iex> Unicode.IDNA.to_ascii("xn--bcher-kva")
      {:ok, "xn--bcher-kva"}

      iex> Unicode.IDNA.to_ascii("not_valid")
      {:error, :disallowed}

      iex> Unicode.IDNA.to_ascii("not_valid", use_std3_ascii_rules: false)
      {:ok, "not_valid"}

      iex> Unicode.IDNA.to_ascii(nil)
      {:error, :invalid_input}

  """
  @spec to_ascii(term(), options) ::
          {:ok, String.t() | [String.t()]} | {:error, error}
  def to_ascii(domain, options \\ [])

  def to_ascii(domain, options) when is_binary(domain) do
    case to_ascii(String.split(domain, @label_separators), options) do
      {:ok, ascii_labels} -> {:ok, Enum.join(ascii_labels, ".")}
      {:error, _} = error -> error
    end
  end

  def to_ascii(labels, options) when is_list(labels) do
    with :ok <- validate_labels(labels),
         {:ok, options} <- validate_options(options),
         {:ok, normalized_labels} <- map_normalize_each(labels, options),
         {:ok, processed_labels} <- process_labels(normalized_labels, options),
         :ok <- check_domain_bidi(processed_labels, options),
         {:ok, ascii_labels} <- encode_labels(processed_labels),
         :ok <- verify_dns_length(ascii_labels, options) do
      {:ok, ascii_labels}
    end
  end

  def to_ascii(_domain, _options) do
    {:error, :invalid_input}
  end

  @doc """
  Applies UTS #46 ToUnicode to a domain name.

  ### Arguments

  * `domain` is either a `t:String.t/0` or a list of label `t:String.t/0`s; see `to_ascii/2` for the shape semantics.

  * `options` is a keyword list. See `to_ascii/2`.

  ### Options

  * The UTS #46 options of `to_ascii/2`, with the same defaults.

  ### Returns

  * `{:ok, unicode_domain}` on success — string in / string out, list in / list out.

  * `{:error, :invalid_input}` or `{:error, :invalid_options}` on input `to_ascii/2` would refuse in the same way.

  * `{:error, reason}` for a domain that fails UTS #46 processing — see the `t:error/0` type.

  ### Examples

      iex> Unicode.IDNA.to_unicode("xn--bcher-kva.de")
      {:ok, "bücher.de"}

      iex> Unicode.IDNA.to_unicode("BÜCHER.DE")
      {:ok, "bücher.de"}

      iex> Unicode.IDNA.to_unicode(["xn--bcher-kva", "de"])
      {:ok, ["bücher", "de"]}

      iex> Unicode.IDNA.to_unicode("xn--bcher-kva")
      {:ok, "bücher"}

      iex> Unicode.IDNA.to_unicode("bücher")
      {:ok, "bücher"}

      iex> Unicode.IDNA.to_unicode("bücher.de", transitional: "yes")
      {:error, :invalid_options}

  """
  @spec to_unicode(term(), options) ::
          {:ok, String.t() | [String.t()]} | {:error, error}
  def to_unicode(domain, options \\ [])

  def to_unicode(domain, options) when is_binary(domain) do
    case to_unicode(String.split(domain, @label_separators), options) do
      {:ok, unicode_labels} -> {:ok, Enum.join(unicode_labels, ".")}
      {:error, _} = error -> error
    end
  end

  def to_unicode(labels, options) when is_list(labels) do
    with :ok <- validate_labels(labels),
         {:ok, options} <- validate_options(options),
         {:ok, normalized_labels} <- map_normalize_each(labels, options),
         {:ok, processed_labels} <- process_labels(normalized_labels, options),
         :ok <- check_domain_bidi(processed_labels, options),
         :ok <- verify_unicode_length(processed_labels, options) do
      {:ok, Enum.map(processed_labels, & &1.text)}
    end
  end

  def to_unicode(_domain, _options) do
    {:error, :invalid_input}
  end

  @doc """
  Returns `true` if `label` is a valid IDNA label under the given options, `false` otherwise.

  Operates on a single label only. Equivalent to `match?({:ok, _}, to_ascii(label, options))` for a binary input that does not contain a label separator.

  ### Arguments

  * `label` is a `t:String.t/0` containing one domain label.

  * `options` is a keyword list. See `to_ascii/2`.

  ### Options

  * The UTS #46 options of `to_ascii/2`, with the same defaults.

  ### Returns

  * `true` if `label` is valid.

  * `false` if it is not, including when `label` is not a valid UTF-8 string or `options` is invalid.

  ### Examples

      iex> Unicode.IDNA.valid_label?("bücher")
      true

      iex> Unicode.IDNA.valid_label?("not_valid")
      false

      iex> Unicode.IDNA.valid_label?("not_valid", use_std3_ascii_rules: false)
      true

  """
  @spec valid_label?(term(), options) :: boolean
  def valid_label?(label, options \\ [])

  def valid_label?(label, options) when is_binary(label) do
    match?({:ok, _}, to_ascii([label], options))
  end

  def valid_label?(_label, _options) do
    false
  end

  @doc """
  Applies UTS #46 ToASCII to a host as a `Host` header or a URL's authority writes it: a domain name or an IP address, optionally followed by a port.

  `to_ascii/2` treats its input as domain labels only. This function first recognises the parts of a host that are not labels:

  * an IPv4 address (`127.0.0.1`), an IPv6 address (`::1`) or a bracketed IPv6 address (`[::1]`) is returned in its canonical form, unchanged by IDNA processing. An IPv6 address is written as the WHATWG URL Standard writes it, and so as browsers send it in a `Host` or `Origin` header: lowercase hexadecimal, the first longest run of two or more zero groups compressed to `::`, and no dotted IPv4 tail (`::ffff:1.2.3.4` is `::ffff:102:304`).

  * a port (`bücher.de:8080`, `[::1]:4000`) is checked to be a decimal number from 0 to 65535 and is kept.

  * a trailing root dot (`bücher.de.`) is kept, rather than refused as an empty label.

  * a domain name whose last label is a number must be a valid IPv4 address, as in the WHATWG URL Standard, so `1.2.3.256` and `0x7f.1` are refused rather than taken as names. IPv4 addresses are read strictly: leading zeros, octal and hexadecimal parts and shortened forms (`127.1`) are refused.

  ### Arguments

  * `host` is a `t:String.t/0` holding a domain name, an IPv4 address, an IPv6 address with or without brackets, and an optional `:port`. A port may only follow a domain name, an IPv4 address or a bracketed IPv6 address.

  * `options` is a keyword list of UTS #46 options applied to a domain name. See the type `t:options/0`.

  ### Options

  * The UTS #46 options of `to_ascii/2`, with the same defaults.

  ### Returns

  * `{:ok, ascii_host}` on success: the domain name in ASCII, or the canonical IP address, followed by the port if there was one.

  * `{:error, :invalid_ip_address}` for an IP address that is malformed, carries an IPv6 zone (`%eth0`), or a domain name whose last label is a number but which is not a valid IPv4 address.

  * `{:error, :invalid_port}` for a port that is not a decimal number from 0 to 65535.

  * `{:error, reason}` for any other failure, as `to_ascii/2` returns it.

  ### Examples

      iex> Unicode.IDNA.host_to_ascii("Bücher.de:8080")
      {:ok, "xn--bcher-kva.de:8080"}

      iex> Unicode.IDNA.host_to_ascii("bücher.de.")
      {:ok, "xn--bcher-kva.de."}

      iex> Unicode.IDNA.host_to_ascii("[0:0:0:0:0:0:0:1]:4000")
      {:ok, "[::1]:4000"}

      iex> Unicode.IDNA.host_to_ascii("127.0.0.1")
      {:ok, "127.0.0.1"}

      iex> Unicode.IDNA.host_to_ascii("1.2.3.256")
      {:error, :invalid_ip_address}

      iex> Unicode.IDNA.host_to_ascii("bücher.de:99999")
      {:error, :invalid_port}

  """
  @spec host_to_ascii(term(), options) :: {:ok, String.t()} | {:error, error}
  def host_to_ascii(host, options \\ []) do
    convert_host(host, options, &to_ascii/2)
  end

  @doc """
  Applies UTS #46 ToUnicode to a host as a `Host` header or a URL's authority writes it.

  The host is read as `host_to_ascii/2` reads it: an IP address is returned in its canonical form, a port and a trailing root dot are kept, and only a domain name is converted.

  ### Arguments

  * `host` is a `t:String.t/0`; see `host_to_ascii/2`.

  * `options` is a keyword list of UTS #46 options. See the type `t:options/0`.

  ### Options

  * The UTS #46 options of `to_ascii/2`, with the same defaults.

  ### Returns

  * `{:ok, unicode_host}` on success.

  * `{:error, reason}` on failure, as `host_to_ascii/2` returns it.

  ### Examples

      iex> Unicode.IDNA.host_to_unicode("xn--bcher-kva.de:8080")
      {:ok, "bücher.de:8080"}

      iex> Unicode.IDNA.host_to_unicode("[::1]")
      {:ok, "[::1]"}

  """
  @spec host_to_unicode(term(), options) :: {:ok, String.t()} | {:error, error}
  def host_to_unicode(host, options \\ []) do
    convert_host(host, options, &to_unicode/2)
  end

  @doc """
  Returns the form of a domain name to show to a person: each label in Unicode where that is safe, and in its ASCII (`xn--`) form where it is not.

  UTS #46 ToUnicode (`to_unicode/2`) returns any valid label in Unicode, including one built to look like another, such as `аpple` with a Cyrillic `а`. This function applies the UTS #39 checks in `Unicode.IDNA.Security.safe_label?/2` to each label and leaves a label that fails them in ASCII, so that a spoof reads as `xn--pple-43d` rather than as `apple`. Browsers decide which domain names to show in Unicode in the same way.

  The form returned is for display only. Store and compare the ASCII form from `to_ascii/2`.

  ### Arguments

  * `domain` is either a `t:String.t/0` or a list of label `t:String.t/0`s; see `to_ascii/2` for the shape semantics.

  * `options` is a keyword list of options.

  ### Options

  * The UTS #46 options of `to_unicode/2`. See the type `t:options/0`.

  * `:restriction_level` is the least restrictive UTS #39 restriction level a label may have and still be shown in Unicode. The default is `:moderately_restrictive`. See `Unicode.IDNA.Security.safe_label?/2`.

  * `:allowed_confusable_scripts` is a list of scripts, such as `[:cyrillic]`, whose labels are shown in Unicode even when every letter has an ASCII look-alike. The default is `[]`.

  ### Returns

  * `{:ok, display_domain}` on success — string in / string out, list in / list out.

  * `{:error, reason}` on failure, as `to_unicode/2` returns it.

  ### Examples

      iex> Unicode.IDNA.to_display("xn--bcher-kva.de")
      {:ok, "bücher.de"}

      iex> Unicode.IDNA.to_display("xn--pple-43d.com")
      {:ok, "xn--pple-43d.com"}

      iex> Unicode.IDNA.to_display("рус.рф")
      {:ok, "xn--p1acf.рф"}

      iex> Unicode.IDNA.to_display("рус.рф", allowed_confusable_scripts: [:cyrillic])
      {:ok, "рус.рф"}

  """
  @spec to_display(term(), options) :: {:ok, String.t() | [String.t()]} | {:error, error}
  def to_display(domain, options \\ [])

  def to_display(domain, options) when is_binary(domain) do
    case to_display(String.split(domain, @label_separators), options) do
      {:ok, display_labels} -> {:ok, Enum.join(display_labels, ".")}
      {:error, _} = error -> error
    end
  end

  def to_display(labels, options) when is_list(labels) do
    with {:ok, unicode_labels} <- to_unicode(labels, options) do
      display_labels(unicode_labels, options, [])
    end
  end

  def to_display(_domain, _options) do
    {:error, :invalid_input}
  end

  @doc """
  Returns the form of a host to show to a person.

  The host is read as `host_to_ascii/2` reads it, and its domain name is shown as `to_display/2` shows it: IP addresses in canonical form, and each label in Unicode only where that is safe.

  ### Arguments

  * `host` is a `t:String.t/0`; see `host_to_ascii/2`.

  * `options` is a keyword list of options; see `to_display/2`.

  ### Options

  * The options of `to_display/2`, with the same defaults.

  ### Returns

  * `{:ok, display_host}` on success.

  * `{:error, reason}` on failure, as `host_to_ascii/2` returns it.

  ### Examples

      iex> Unicode.IDNA.host_to_display("xn--bcher-kva.de:8080")
      {:ok, "bücher.de:8080"}

      iex> Unicode.IDNA.host_to_display("аррӏе.com")
      {:ok, "xn--80ak6aa92e.com"}

  """
  @spec host_to_display(term(), options) :: {:ok, String.t()} | {:error, error}
  def host_to_display(host, options \\ []) do
    convert_host(host, options, &to_display/2)
  end

  defp display_labels([], _options, displayed) do
    {:ok, Enum.reverse(displayed)}
  end

  defp display_labels([label | rest], options, displayed) do
    if Security.safe_label?(label, options) do
      display_labels(rest, options, [label | displayed])
    else
      ascii_label(label, rest, options, displayed)
    end
  end

  defp ascii_label(label, rest, options, displayed) do
    case Punycode.encode(label) do
      {:ok, encoded} -> display_labels(rest, options, [@ace_prefix <> encoded | displayed])
      {:error, :overflow} -> {:error, :punycode_overflow}
      {:error, :invalid_input} -> {:error, :invalid_input}
    end
  end

  ## Input checks

  # Every label is a valid UTF-8 binary, and the list is proper.
  defp validate_labels([]) do
    :ok
  end

  defp validate_labels([label | rest]) when is_binary(label) do
    if String.valid?(label) do
      validate_labels(rest)
    else
      {:error, :invalid_input}
    end
  end

  defp validate_labels(_labels) do
    {:error, :invalid_input}
  end

  # A keyword list whose known options are booleans. Unknown keys are
  # ignored, as they always have been.
  defp validate_options(options) when is_list(options) do
    if Keyword.keyword?(options) and Enum.all?(options, &valid_option?/1) do
      {:ok, Keyword.merge(@default_options, options)}
    else
      {:error, :invalid_options}
    end
  end

  defp validate_options(_options) do
    {:error, :invalid_options}
  end

  defp valid_option?({key, value}) when key in @option_keys do
    is_boolean(value)
  end

  defp valid_option?({:restriction_level, level}) do
    level in Security.restriction_levels()
  end

  defp valid_option?({:allowed_confusable_scripts, scripts}) do
    atom_list?(scripts)
  end

  defp valid_option?({_key, _value}) do
    true
  end

  defp atom_list?([]) do
    true
  end

  defp atom_list?([script | rest]) when is_atom(script) do
    atom_list?(rest)
  end

  defp atom_list?(_other) do
    false
  end

  ## Hosts

  # A host is split into the address or name and the port, the name
  # is converted, and the port is written back.
  defp convert_host(host, options, convert) when is_binary(host) do
    with :ok <- validate_labels([host]),
         {:ok, _options} <- validate_options(options),
         {:ok, address_or_name, port} <- split_host(host),
         {:ok, converted} <- convert_address_or_name(address_or_name, options, convert) do
      {:ok, join_port(converted, port)}
    end
  end

  defp convert_host(_host, _options, _convert) do
    {:error, :invalid_input}
  end

  # A bracketed IPv6 address, which may carry a port.
  defp split_host("[" <> rest) do
    case String.split(rest, "]", parts: 2) do
      [literal, after_bracket] -> split_bracketed(literal, after_bracket)
      [_unclosed] -> {:error, :invalid_ip_address}
    end
  end

  # A bare IPv6 address cannot carry a port; anything else is a name
  # or an IPv4 address with an optional port.
  defp split_host(host) do
    case parse_ipv6(host) do
      {:ok, address} -> {:ok, {:bare_ipv6, address}, nil}
      {:error, :invalid_ip_address} -> split_name(host)
    end
  end

  defp split_bracketed(literal, after_bracket) do
    with {:ok, address} <- parse_ipv6(literal),
         {:ok, port} <- port_after_bracket(after_bracket) do
      {:ok, {:ipv6, address}, port}
    end
  end

  defp port_after_bracket("") do
    {:ok, nil}
  end

  defp port_after_bracket(":" <> port) do
    parse_port(port)
  end

  defp port_after_bracket(_other) do
    {:error, :invalid_port}
  end

  defp split_name(host) do
    case String.split(host, ":") do
      [name] -> {:ok, {:name, name}, nil}
      [name, port] -> name_with_port(name, port)
      _more_colons -> {:error, :invalid_ip_address}
    end
  end

  defp name_with_port(name, port) do
    with {:ok, port} <- parse_port(port) do
      {:ok, {:name, name}, port}
    end
  end

  # The zone of a link-local address (`fe80::1%eth0`) is refused:
  # `:inet` accepts it and drops it, which would change the address.
  defp parse_ipv6(literal) do
    if String.contains?(literal, "%") do
      {:error, :invalid_ip_address}
    else
      ipv6_address(:inet.parse_ipv6strict_address(String.to_charlist(literal)))
    end
  end

  defp ipv6_address({:ok, address}) do
    {:ok, address}
  end

  defp ipv6_address({:error, _reason}) do
    {:error, :invalid_ip_address}
  end

  defp parse_port(port) when byte_size(port) in 1..5 do
    if ascii_digits?(port) and String.to_integer(port) <= 65_535 do
      {:ok, String.to_integer(port)}
    else
      {:error, :invalid_port}
    end
  end

  defp parse_port(_port) do
    {:error, :invalid_port}
  end

  defp convert_address_or_name({:ipv6, address}, _options, _convert) do
    {:ok, "[" <> serialize_ipv6(address) <> "]"}
  end

  defp convert_address_or_name({:bare_ipv6, address}, _options, _convert) do
    {:ok, serialize_ipv6(address)}
  end

  defp convert_address_or_name({:name, name}, options, convert) do
    {name, root} = split_root(name)

    with {:ok, converted} <- convert.(name, options) do
      name_or_ipv4(converted, root)
    end
  end

  # A trailing label separator names the root. It is kept, written
  # as `.`, instead of being refused as an empty label.
  defp split_root(name) do
    case Enum.find(@label_separators, &String.ends_with?(name, &1)) do
      nil -> {name, ""}
      separator -> {binary_part(name, 0, byte_size(name) - byte_size(separator)), "."}
    end
  end

  # WHATWG URL Standard "ends in a number": a host whose last label is
  # numeric is an IPv4 address or nothing. An IPv4 address has no
  # root label, so a trailing dot is dropped from one.
  defp name_or_ipv4(converted, root) do
    if ends_in_number?(converted) do
      parse_ipv4(converted)
    else
      {:ok, converted <> root}
    end
  end

  defp ends_in_number?(name) do
    last_label =
      name
      |> String.split(".")
      |> List.last()

    numeric_label?(last_label)
  end

  defp numeric_label?("0x" <> hex) do
    hex_digits?(hex)
  end

  defp numeric_label?("0X" <> hex) do
    hex_digits?(hex)
  end

  defp numeric_label?(label) do
    label != "" and ascii_digits?(label)
  end

  defp parse_ipv4(name) do
    case :inet.parse_ipv4strict_address(String.to_charlist(name)) do
      {:ok, address} -> {:ok, List.to_string(:inet.ntoa(address))}
      {:error, _reason} -> {:error, :invalid_ip_address}
    end
  end

  defp ascii_digits?(text) do
    text
    |> :binary.bin_to_list()
    |> Enum.all?(&(&1 in ?0..?9))
  end

  defp hex_digits?(text) do
    text
    |> :binary.bin_to_list()
    |> Enum.all?(&(&1 in ?0..?9 or &1 in ?a..?f or &1 in ?A..?F))
  end

  # WHATWG URL Standard IPv6 serializer. `:inet.ntoa/1` is not used
  # because it writes any address in `::/96` other than `::` and `::1`
  # with a dotted IPv4 tail (`::2` as `::0.0.0.2`), which no browser
  # sends.
  defp serialize_ipv6(address) do
    pieces = Tuple.to_list(address)

    case longest_zero_run(pieces) do
      {start, run_length} ->
        {before_run, from_run} = Enum.split(pieces, start)
        join_pieces(before_run) <> "::" <> join_pieces(Enum.drop(from_run, run_length))

      nil ->
        join_pieces(pieces)
    end
  end

  # The first longest run of two or more zero pieces, as
  # `{start_index, length}`, or `nil`.
  defp longest_zero_run(pieces) do
    pieces
    |> Enum.with_index()
    |> Enum.chunk_by(fn {piece, _index} -> piece == 0 end)
    |> Enum.filter(fn [{piece, _index} | _rest] -> piece == 0 end)
    |> Enum.max_by(&length/1, fn -> [] end)
    |> zero_run()
  end

  defp zero_run([{0, start}, _second | _rest] = run) do
    {start, length(run)}
  end

  defp zero_run(_shorter) do
    nil
  end

  defp join_pieces(pieces) do
    Enum.map_join(pieces, ":", &String.downcase(Integer.to_string(&1, 16)))
  end

  defp join_port(host, nil) do
    host
  end

  defp join_port(host, port) do
    host <> ":" <> Integer.to_string(port)
  end

  ## Internal pipeline

  # UTS #46 §4 step 1 (Map) and step 2 (Normalize), applied per
  # label. Splitting on the four IDNA separators *before* mapping is
  # equivalent to mapping then splitting because the only code
  # points that map to U+002E are the three separators themselves
  # (U+3002, U+FF0E, U+FF61) — see the IDNA mapping table.
  defp map_normalize_each(labels, options) do
    Enum.reduce_while(labels, {:ok, []}, fn label, {:ok, acc} ->
      case map_codepoints(label, options) do
        {:ok, mapped} ->
          normalized = :unicode.characters_to_nfc_binary(mapped)
          {:cont, {:ok, [normalized | acc]}}

        {:error, _} = error ->
          {:halt, error}
      end
    end)
    |> case do
      {:ok, reversed} -> {:ok, Enum.reverse(reversed)}
      error -> error
    end
  end

  defp map_codepoints(domain, options) do
    transitional? = Keyword.fetch!(options, :transitional)

    domain
    |> String.to_charlist()
    |> Enum.reduce_while([], fn cp, acc ->
      case map_codepoint(cp, transitional?) do
        {:ok, replacement} -> {:cont, [replacement | acc]}
        :error -> {:halt, :error}
      end
    end)
    |> case do
      :error -> {:error, :disallowed}
      reversed -> {:ok, reversed |> Enum.reverse() |> List.flatten() |> List.to_string()}
    end
  end

  defp map_codepoint(cp, transitional?) do
    case Mapping.lookup(cp) do
      {:valid, _} -> {:ok, [cp]}
      {:ignored, _} -> {:ok, []}
      {:mapped, target} -> {:ok, expand_deviations(target, transitional?)}
      {:deviation, target} when transitional? -> {:ok, target}
      {:deviation, _} -> {:ok, [cp]}
      {:disallowed, _} -> :error
    end
  end

  # Under transitional processing, a `mapped` target may itself
  # contain a deviation code point (e.g. U+1E9E ẞ → U+00DF ß → "ss"
  # under transitional). UTS #46's mapping is specified per source
  # code point but in practice implementations expand the chain so
  # that uppercase ẞ also becomes "ss" — match the IdnaTestV2 suite
  # by walking the target list once and re-mapping any deviations.
  defp expand_deviations(target, false), do: target

  defp expand_deviations(target, true) do
    Enum.flat_map(target, fn t ->
      case Mapping.lookup(t) do
        {:deviation, dev_target} -> dev_target
        _ -> [t]
      end
    end)
  end

  # UTS #46 §4 step 4 (Convert/Validate). For each label, if it
  # starts with `xn--`, attempt Punycode decode and use the U-label;
  # then run the §4.1 validity criteria.
  defp process_labels(labels, options) do
    labels
    |> Enum.reduce_while({:ok, []}, fn label, {:ok, acc} ->
      case process_one_label(label, options) do
        {:ok, processed} -> {:cont, {:ok, [processed | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, reversed} -> {:ok, Enum.reverse(reversed)}
      error -> error
    end
  end

  # A processed label record: original text after decode + ACE flag.
  # The ACE flag suppresses CheckHyphens and indicates the label
  # should be re-encoded with `xn--` on output.
  defp process_one_label("", _options), do: {:ok, %{text: "", from_ace?: false, ascii?: true}}

  defp process_one_label(label, options) do
    with {:ok, text, from_ace?} <- maybe_decode_ace(label),
         :ok <- validate_label(text, from_ace?, options) do
      {:ok, %{text: text, from_ace?: from_ace?, ascii?: ascii?(text)}}
    end
  end

  defp maybe_decode_ace(label) do
    case label do
      <<prefix::binary-size(4), rest::binary>> when rest != "" ->
        if String.downcase(prefix) == @ace_prefix do
          decode_ace_label(rest)
        else
          {:ok, label, false}
        end

      _ ->
        {:ok, label, false}
    end
  end

  # Decode the Punycode payload, verify the decoded form is already
  # in NFC (V1: a U-label that decodes to a non-NFC sequence is an
  # error, since the encoder would have normalized first), and
  # reject ACE labels that decode to a pure-ASCII string (P4) —
  # those are spurious uses of the `xn--` prefix that round-trip
  # differently.
  defp decode_ace_label(rest) do
    with {:ok, decoded} <- punycode_decode(rest),
         :ok <- check_nfc(decoded),
         :ok <- reject_pure_ascii(decoded) do
      {:ok, decoded, true}
    end
  end

  defp check_nfc(text) do
    if :unicode.characters_to_nfc_binary(text) == text do
      :ok
    else
      {:error, :punycode_invalid}
    end
  end

  defp punycode_decode(rest) do
    case Punycode.decode(rest) do
      {:ok, decoded} -> {:ok, decoded}
      {:error, :overflow} -> {:error, :punycode_overflow}
      {:error, :invalid_input} -> {:error, :punycode_invalid}
    end
  end

  defp reject_pure_ascii(text) do
    if ascii?(text), do: {:error, :punycode_invalid}, else: :ok
  end

  # UTS #46 §4.1 Validity Criteria.
  defp validate_label("", _from_ace?, _options), do: :ok

  defp validate_label(label, from_ace?, options) do
    with :ok <- check_hyphens(label, from_ace?, options),
         :ok <- check_leading_combining_mark(label),
         :ok <- check_codepoint_status(label, options) do
      check_joiners(label, options)
    end
  end

  defp check_hyphens(label, _from_ace?, options) do
    if Keyword.fetch!(options, :check_hyphens) do
      hyphen_violation(label)
    else
      :ok
    end
  end

  defp hyphen_violation(label) do
    cond do
      String.starts_with?(label, "-") -> {:error, :hyphen_violation}
      String.ends_with?(label, "-") -> {:error, :hyphen_violation}
      double_hyphen_at_3_4?(label) -> {:error, :hyphen_violation}
      true -> :ok
    end
  end

  defp double_hyphen_at_3_4?(label) do
    case String.to_charlist(label) do
      [_, _, ?-, ?- | _] -> true
      _ -> false
    end
  end

  defp check_leading_combining_mark(label) do
    [first | _] = String.to_charlist(label)
    category = Unicode.GeneralCategory.category(first)

    if category in [:Mc, :Me, :Mn] do
      {:error, :leading_combining_mark}
    else
      :ok
    end
  end

  # UTS #46 §4.1 step 6 (and step 4 of the validity criteria for
  # post-mapping content). Each code point in the label must be
  # `:valid` (or `:deviation` in non-transitional mode). With STD3
  # enforcement, ASCII characters not in `[a-zA-Z0-9-]` are rejected.
  # Deviation code points are always considered valid here. The
  # `:transitional` flag only governs how deviations are handled in
  # the *input mapping* phase: under transitional processing they
  # have already been replaced by their target in `map_codepoints/2`,
  # so any deviation that survives to this point can only have
  # arrived via Punycode decoding of an ACE label. UTS #46 §4.1 step
  # 6's stricter wording (transitional ⇒ only `:valid`) is
  # contradicted by the IdnaTestV2 conformance suite, which treats
  # post-decode deviations as valid in both modes.
  defp check_codepoint_status(label, options) do
    std3? = Keyword.fetch!(options, :use_std3_ascii_rules)

    label
    |> String.to_charlist()
    |> check_codepoints(std3?)
  end

  defp check_codepoints([], _std3?) do
    :ok
  end

  defp check_codepoints([cp | rest], std3?) do
    if codepoint_valid?(cp, std3?) do
      check_codepoints(rest, std3?)
    else
      {:error, :disallowed}
    end
  end

  defp codepoint_valid?(cp, std3?) when cp < 0x80 do
    not std3? or std3_valid_ascii?(cp)
  end

  defp codepoint_valid?(cp, _std3?) do
    case Mapping.lookup(cp) do
      {:valid, _} -> true
      {:deviation, _} -> true
      _other -> false
    end
  end

  defp std3_valid_ascii?(cp) when cp in ?a..?z, do: true
  defp std3_valid_ascii?(cp) when cp in ?A..?Z, do: true
  defp std3_valid_ascii?(cp) when cp in ?0..?9, do: true
  defp std3_valid_ascii?(?-), do: true
  defp std3_valid_ascii?(_), do: false

  defp check_joiners(label, options) do
    if Keyword.fetch!(options, :check_joiners), do: Context.validate(label), else: :ok
  end

  # RFC 5893 §1.4: A domain name is *bidi* if any label contains an
  # R, AL or AN character. In a bidi domain, every label (including
  # LTR labels) must satisfy the RFC 5893 bidi rule.
  defp check_domain_bidi(labels, options) do
    if Keyword.fetch!(options, :check_bidi) and bidi_domain?(labels) do
      validate_bidi_labels(labels)
    else
      :ok
    end
  end

  defp validate_bidi_labels([]) do
    :ok
  end

  defp validate_bidi_labels([%{text: text} | rest]) do
    case Bidi.validate_in_bidi_domain(text) do
      :ok -> validate_bidi_labels(rest)
      {:error, _} = error -> error
    end
  end

  defp bidi_domain?(labels) do
    Enum.any?(labels, fn %{text: text} ->
      text
      |> String.to_charlist()
      |> Enum.any?(&(BidiClass.bidi_class(&1) in [:r, :al, :an]))
    end)
  end

  # Encode each U-label to ASCII (Punycode + `xn--` if any non-ASCII).
  defp encode_labels(labels) do
    labels
    |> Enum.reduce_while({:ok, []}, fn label, {:ok, acc} ->
      case encode_label(label) do
        {:ok, encoded} -> {:cont, {:ok, [encoded | acc]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> case do
      {:ok, reversed} -> {:ok, Enum.reverse(reversed)}
      error -> error
    end
  end

  defp encode_label(%{text: "", ascii?: true}), do: {:ok, ""}
  defp encode_label(%{text: text, ascii?: true}), do: {:ok, text}

  defp encode_label(%{text: text, ascii?: false}) do
    case Punycode.encode(text) do
      {:ok, encoded} -> {:ok, @ace_prefix <> encoded}
      {:error, :overflow} -> {:error, :punycode_overflow}
      {:error, :invalid_input} -> {:error, :invalid_input}
    end
  end

  defp ascii?(text), do: text |> :binary.bin_to_list() |> Enum.all?(&(&1 < 0x80))

  # RFC 1035 — DNS labels must be 1–63 octets, full domain ≤ 253
  # octets (excluding the optional trailing `.`).
  defp verify_dns_length(labels, options) when is_list(options) do
    if Keyword.fetch!(options, :verify_dns_length) do
      do_verify_dns_length(labels)
    else
      :ok
    end
  end

  defp do_verify_dns_length(labels) do
    cond do
      labels == [] or labels == [""] -> {:error, :empty_label}
      Enum.any?(labels, &(&1 == "")) -> {:error, :empty_label}
      Enum.any?(labels, &(byte_size(&1) > 63)) -> {:error, :label_too_long}
      byte_size(Enum.join(labels, ".")) > 253 -> {:error, :domain_too_long}
      true -> :ok
    end
  end

  # The Unicode-side equivalent of the DNS length check. UTS #46
  # X4_2 fires when an *interior* label is empty; the trailing root
  # label of an FQDN is permitted (this is the divergence from
  # `do_verify_dns_length/1`, which rejects trailing roots too in
  # accordance with the IdnaTestV2 conformance suite).
  defp verify_unicode_length(labels, options) do
    if Keyword.fetch!(options, :verify_dns_length) do
      texts = Enum.map(labels, & &1.text)
      interior = drop_trailing_root(texts)

      cond do
        interior == [] -> {:error, :empty_label}
        Enum.any?(interior, &(&1 == "")) -> {:error, :empty_label}
        true -> :ok
      end
    else
      :ok
    end
  end

  defp drop_trailing_root([]), do: []

  defp drop_trailing_root(labels) do
    case List.last(labels) do
      "" -> Enum.drop(labels, -1)
      _ -> labels
    end
  end
end
