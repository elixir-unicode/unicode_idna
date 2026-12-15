defmodule Unicode.IDNA.Test do
  use ExUnit.Case

  doctest Unicode.IDNA
  doctest Unicode.IDNA.Punycode
  doctest Unicode.IDNA.Mapping
  doctest Unicode.IDNA.Bidi
  doctest Unicode.IDNA.Context

  @invalid_inputs [
    nil,
    :"",
    :atom,
    123,
    1.5,
    %{},
    {"a", "com"},
    <<0xFF, 0xFE>>,
    "a" <> <<0xC3>>,
    [nil],
    ["a", 1],
    [<<0xFF>>],
    ["a" | "b"]
  ]

  @invalid_options [
    nil,
    %{},
    [:transitional],
    [{"transitional", true}],
    [transitional: "yes"],
    [check_hyphens: nil],
    [check_bidi: 1],
    [check_joiners: :maybe],
    [use_std3_ascii_rules: "false"],
    [verify_dns_length: []],
    [{:transitional, true} | :tail]
  ]

  describe "to_ascii/2" do
    test "ASCII labels are downcased and returned as-is" do
      assert Unicode.IDNA.to_ascii("ASCII") == {:ok, "ascii"}
      assert Unicode.IDNA.to_ascii("a-b-c") == {:ok, "a-b-c"}
    end

    test "non-ASCII labels are Punycode-encoded with the xn-- prefix" do
      assert Unicode.IDNA.to_ascii("bücher") == {:ok, "xn--bcher-kva"}
      assert Unicode.IDNA.to_ascii("München") == {:ok, "xn--mnchen-3ya"}
      assert Unicode.IDNA.to_ascii("日本") == {:ok, "xn--wgv71a"}
      assert Unicode.IDNA.to_ascii("☃") == {:ok, "xn--n3h"}
    end

    test "ACE-form labels are accepted and re-emitted unchanged" do
      assert Unicode.IDNA.to_ascii("xn--bcher-kva") == {:ok, "xn--bcher-kva"}
      assert Unicode.IDNA.to_ascii("XN--BCHER-KVA") == {:ok, "xn--bcher-kva"}
    end

    test "STD3-disallowed ASCII characters are rejected by default" do
      assert Unicode.IDNA.to_ascii("not_valid") == {:error, :disallowed}
      assert Unicode.IDNA.to_ascii("a&b") == {:error, :disallowed}
    end

    test "STD3 check can be relaxed" do
      assert Unicode.IDNA.to_ascii("not_valid", use_std3_ascii_rules: false) ==
               {:ok, "not_valid"}
    end

    test "leading and trailing hyphens are rejected by check_hyphens" do
      assert Unicode.IDNA.to_ascii("-leading") == {:error, :hyphen_violation}
      assert Unicode.IDNA.to_ascii("trailing-") == {:error, :hyphen_violation}
    end

    test "double hyphen at positions 3-4 is rejected by check_hyphens" do
      assert Unicode.IDNA.to_ascii("ab--cd") == {:error, :hyphen_violation}
    end

    test "check_hyphens can be disabled" do
      assert Unicode.IDNA.to_ascii("-leading", check_hyphens: false) == {:ok, "-leading"}
      assert Unicode.IDNA.to_ascii("ab--cd", check_hyphens: false) == {:ok, "ab--cd"}
    end

    test "empty label is an error" do
      assert Unicode.IDNA.to_ascii("") == {:error, :empty_label}
    end

    test "labels longer than 63 octets are rejected" do
      long = String.duplicate("a", 64)
      assert Unicode.IDNA.to_ascii(long) == {:error, :label_too_long}
    end

    test "ignored code points are dropped" do
      # U+00AD soft hyphen has status :ignored
      assert Unicode.IDNA.to_ascii("ab­c") == {:ok, "abc"}
    end

    test "deviation: ß becomes ss in transitional mode but is preserved in nontransitional" do
      assert Unicode.IDNA.to_ascii("faß", transitional: true) == {:ok, "fass"}
      assert Unicode.IDNA.to_ascii("faß") == {:ok, "xn--fa-hia"}
    end

    test "returns :invalid_input for anything that is not UTF-8 text or a list of it" do
      for input <- @invalid_inputs do
        assert Unicode.IDNA.to_ascii(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for options that are not a keyword list of booleans" do
      for options <- @invalid_options do
        assert Unicode.IDNA.to_ascii("bücher.de", options) == {:error, :invalid_options},
               inspect(options)

        assert Unicode.IDNA.to_ascii(["bücher", "de"], options) == {:error, :invalid_options},
               inspect(options)
      end
    end

    test "ignores option keys it does not know" do
      assert Unicode.IDNA.to_ascii("bücher.de", unknown: :value) == {:ok, "xn--bcher-kva.de"}
    end

    test "empty input is an empty label, not invalid input" do
      assert Unicode.IDNA.to_ascii("") == {:error, :empty_label}
      assert Unicode.IDNA.to_ascii([]) == {:error, :empty_label}
    end
  end

  describe "to_unicode/2" do
    test "decodes ACE labels back to Unicode" do
      assert Unicode.IDNA.to_unicode("xn--bcher-kva") == {:ok, "bücher"}
      assert Unicode.IDNA.to_unicode("xn--mnchen-3ya") == {:ok, "münchen"}
    end

    test "ACE prefix is matched case-insensitively" do
      assert Unicode.IDNA.to_unicode("XN--BCHER-KVA") == {:ok, "bücher"}
    end

    test "Unicode labels pass through (mapped + normalized)" do
      assert Unicode.IDNA.to_unicode("bücher") == {:ok, "bücher"}
      assert Unicode.IDNA.to_unicode("ASCII") == {:ok, "ascii"}
    end

    test "rejects malformed Punycode" do
      assert Unicode.IDNA.to_unicode("xn--!!") == {:error, :punycode_invalid}
    end

    test "returns :invalid_input for anything that is not UTF-8 text or a list of it" do
      for input <- @invalid_inputs do
        assert Unicode.IDNA.to_unicode(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for options that are not a keyword list of booleans" do
      for options <- @invalid_options do
        assert Unicode.IDNA.to_unicode("xn--bcher-kva.de", options) ==
                 {:error, :invalid_options},
               inspect(options)
      end
    end
  end

  describe "valid_label?/2" do
    test "true for labels that ToASCII accepts" do
      assert Unicode.IDNA.valid_label?("bücher")
      assert Unicode.IDNA.valid_label?("ASCII")
      assert Unicode.IDNA.valid_label?("xn--bcher-kva")
    end

    test "false for labels that ToASCII rejects" do
      refute Unicode.IDNA.valid_label?("not_valid")
      refute Unicode.IDNA.valid_label?("-bad")
      refute Unicode.IDNA.valid_label?("")
    end

    test "false for input that is not a UTF-8 string" do
      for input <- @invalid_inputs do
        refute Unicode.IDNA.valid_label?(input), inspect(input)
      end
    end

    test "false for invalid options" do
      for options <- @invalid_options do
        refute Unicode.IDNA.valid_label?("bücher", options), inspect(options)
      end
    end
  end

  describe "host_to_ascii/2" do
    test "converts a domain name and keeps a port and a trailing root dot" do
      assert Unicode.IDNA.host_to_ascii("Bücher.DE") == {:ok, "xn--bcher-kva.de"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:8080") == {:ok, "xn--bcher-kva.de:8080"}
      assert Unicode.IDNA.host_to_ascii("bücher.de.") == {:ok, "xn--bcher-kva.de."}
      assert Unicode.IDNA.host_to_ascii("bücher.de.:443") == {:ok, "xn--bcher-kva.de.:443"}
      assert Unicode.IDNA.host_to_ascii("bücher。de。") == {:ok, "xn--bcher-kva.de."}
      assert Unicode.IDNA.host_to_ascii("localhost:4000") == {:ok, "localhost:4000"}
    end

    test "returns IPv4 addresses in canonical form" do
      assert Unicode.IDNA.host_to_ascii("127.0.0.1") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_ascii("127.0.0.1:4000") == {:ok, "127.0.0.1:4000"}
      assert Unicode.IDNA.host_to_ascii("127.0.0.1.") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_ascii("１２７.０.０.１") == {:ok, "127.0.0.1"}
    end

    test "refuses a name ending in a number that is not a strict IPv4 address" do
      for host <- ["0127.0.0.1", "127.1", "0x7f.0.0.1", "1.2.3.256", "a.123", "a.0x1f", "123"] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_ip_address}, host
      end

      assert Unicode.IDNA.host_to_ascii("a.0xyz") == {:ok, "a.0xyz"}
    end

    test "writes IPv6 addresses as the URL Standard does" do
      assert Unicode.IDNA.host_to_ascii("::1") == {:ok, "::1"}
      assert Unicode.IDNA.host_to_ascii("::") == {:ok, "::"}
      assert Unicode.IDNA.host_to_ascii("::2") == {:ok, "::2"}
      assert Unicode.IDNA.host_to_ascii("0:0:0:0:0:0:0:1") == {:ok, "::1"}
      assert Unicode.IDNA.host_to_ascii("::ffff:1.2.3.4") == {:ok, "::ffff:102:304"}
      assert Unicode.IDNA.host_to_ascii("2001:db8:0:0:1:0:0:1") == {:ok, "2001:db8::1:0:0:1"}
      assert Unicode.IDNA.host_to_ascii("2001:0:0:1:0:0:0:1") == {:ok, "2001:0:0:1::1"}
      assert Unicode.IDNA.host_to_ascii("2001:db8:0:1:1:1:1:1") == {:ok, "2001:db8:0:1:1:1:1:1"}
      assert Unicode.IDNA.host_to_ascii("[2001:DB8::A]:443") == {:ok, "[2001:db8::a]:443"}
    end

    test "a bare IPv6 address takes no port" do
      assert Unicode.IDNA.host_to_ascii("::1:4000") == {:ok, "::1:4000"}
      assert Unicode.IDNA.host_to_ascii("[::1]:4000") == {:ok, "[::1]:4000"}
    end

    test "refuses malformed IP literals and IPv6 zones" do
      for host <- ["[::1", "[1.2.3.4]", "[fe80::1%25eth0]", "fe80::1%lo0", "a:b:c", "[]"] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_ip_address}, host
      end
    end

    test "accepts ports from 0 to 65535 and writes them in decimal" do
      assert Unicode.IDNA.host_to_ascii("bücher.de:0") == {:ok, "xn--bcher-kva.de:0"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:080") == {:ok, "xn--bcher-kva.de:80"}
      assert Unicode.IDNA.host_to_ascii("bücher.de:65535") == {:ok, "xn--bcher-kva.de:65535"}
    end

    test "refuses other ports" do
      for host <- [
            "bücher.de:",
            "bücher.de:65536",
            "bücher.de:-1",
            "bücher.de:８０",
            "bücher.de:1e3",
            "[::1]x",
            "[::1]:",
            "bücher.de:000080"
          ] do
        assert Unicode.IDNA.host_to_ascii(host) == {:error, :invalid_port}, host
      end
    end

    test "returns the UTS #46 error for a name that fails processing" do
      assert Unicode.IDNA.host_to_ascii("") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii(".") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii(":80") == {:error, :empty_label}
      assert Unicode.IDNA.host_to_ascii("not_valid.com") == {:error, :disallowed}
      assert Unicode.IDNA.host_to_ascii("bücher.de：80") == {:error, :disallowed}
      assert Unicode.IDNA.host_to_ascii("xn--zz.com") == {:error, :punycode_invalid}
    end

    test "applies options to the name" do
      assert Unicode.IDNA.host_to_ascii("a_b.com:80", use_std3_ascii_rules: false) ==
               {:ok, "a_b.com:80"}
    end

    test "returns :invalid_input for anything that is not a UTF-8 string" do
      for input <- [nil, :atom, 42, ["bücher.de"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Unicode.IDNA.host_to_ascii(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for invalid options, IP addresses included" do
      for options <- @invalid_options, host <- ["bücher.de", "127.0.0.1", "[::1]"] do
        assert Unicode.IDNA.host_to_ascii(host, options) == {:error, :invalid_options},
               inspect({host, options})
      end
    end
  end

  describe "host_to_unicode/2" do
    test "converts a domain name and keeps a port and a trailing root dot" do
      assert Unicode.IDNA.host_to_unicode("XN--BCHER-KVA.DE") == {:ok, "bücher.de"}
      assert Unicode.IDNA.host_to_unicode("xn--bcher-kva.de:8080") == {:ok, "bücher.de:8080"}
      assert Unicode.IDNA.host_to_unicode("xn--bcher-kva.de.") == {:ok, "bücher.de."}
    end

    test "returns IP addresses as host_to_ascii/2 does" do
      assert Unicode.IDNA.host_to_unicode("127.0.0.1:4000") == {:ok, "127.0.0.1:4000"}
      assert Unicode.IDNA.host_to_unicode("[0:0::1]:4000") == {:ok, "[::1]:4000"}
      assert Unicode.IDNA.host_to_unicode("１２７.０.０.１") == {:ok, "127.0.0.1"}
      assert Unicode.IDNA.host_to_unicode("1.2.3.256") == {:error, :invalid_ip_address}
    end

    test "refuses what host_to_ascii/2 refuses" do
      assert Unicode.IDNA.host_to_unicode("bücher.de:65536") == {:error, :invalid_port}
      assert Unicode.IDNA.host_to_unicode("fe80::1%lo0") == {:error, :invalid_ip_address}
      assert Unicode.IDNA.host_to_unicode("xn--zz.com") == {:error, :punycode_invalid}
      assert Unicode.IDNA.host_to_unicode(nil) == {:error, :invalid_input}
      assert Unicode.IDNA.host_to_unicode("[::1]", check_bidi: 1) == {:error, :invalid_options}
    end
  end

  describe "to_display/2" do
    test "shows safe labels in Unicode" do
      for {domain, display} <- [
            {"xn--bcher-kva.de", "bücher.de"},
            {"москва.рф", "москва.рф"},
            {"ελλάδα.gr", "ελλάδα.gr"},
            {"東京tokyo.jp", "東京tokyo.jp"},
            {"例え.テスト", "例え.テスト"},
            {"۱۲۳.ir", "۱۲۳.ir"},
            {"example.com", "example.com"},
            {"a.b.", "a.b."}
          ] do
        assert Unicode.IDNA.to_display(domain) == {:ok, display}, domain
      end
    end

    test "leaves spoofs in ASCII form, label by label" do
      assert Unicode.IDNA.to_display("аpple.com") == {:ok, "xn--pple-43d.com"}
      assert Unicode.IDNA.to_display("аррӏе.com") == {:ok, "xn--80ak6aa92e.com"}
      assert Unicode.IDNA.to_display("ορο.gr") == {:ok, "xn--0xaaf.gr"}
      assert Unicode.IDNA.to_display("αβγabc.com") == {:ok, "xn--abc-nxcfg.com"}
      assert Unicode.IDNA.to_display("৪0.com") == {:ok, "xn--0-z6d.com"}
      assert Unicode.IDNA.to_display("аррӏе.bücher.de") == {:ok, "xn--80ak6aa92e.bücher.de"}
    end

    test "leaves labels with a joiner in ASCII form, as the identifier profile excludes them" do
      assert Unicode.IDNA.to_display("شبکه‌ها.ir") == {:ok, "xn--mgbb9azea00dw53l.ir"}
    end

    test "applies the display options" do
      assert Unicode.IDNA.to_display("рус.рф") == {:ok, "xn--p1acf.рф"}

      assert Unicode.IDNA.to_display("рус.рф", allowed_confusable_scripts: [:cyrillic]) ==
               {:ok, "рус.рф"}

      assert Unicode.IDNA.to_display("abcδ.com", restriction_level: :minimally_restrictive) ==
               {:ok, "abcδ.com"}

      assert Unicode.IDNA.to_display("abcก.com") == {:ok, "abcก.com"}

      assert Unicode.IDNA.to_display("abcก.com", restriction_level: :highly_restrictive) ==
               {:ok, "xn--abc-gkl.com"}
    end

    test "mirrors the input shape" do
      assert Unicode.IDNA.to_display(["xn--80ak6aa92e", "com"]) ==
               {:ok, ["xn--80ak6aa92e", "com"]}

      assert Unicode.IDNA.to_display(["xn--bcher-kva", "de"]) == {:ok, ["bücher", "de"]}
    end

    test "returns the error to_unicode/2 returns" do
      assert Unicode.IDNA.to_display("xn--zz.com") == {:error, :punycode_invalid}
      assert Unicode.IDNA.to_display("") == {:error, :empty_label}

      for input <- @invalid_inputs do
        assert Unicode.IDNA.to_display(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for invalid options, display options included" do
      for options <-
            @invalid_options ++
              [
                [restriction_level: :bogus],
                [restriction_level: "moderately_restrictive"],
                [allowed_confusable_scripts: :cyrillic],
                [allowed_confusable_scripts: ["cyrillic"]],
                [allowed_confusable_scripts: [:cyrillic | :greek]]
              ] do
        assert Unicode.IDNA.to_display("bücher.de", options) == {:error, :invalid_options},
               inspect(options)
      end
    end
  end

  describe "host_to_display/2" do
    test "shows the host's domain name as to_display/2 does" do
      assert Unicode.IDNA.host_to_display("xn--bcher-kva.de:8080") == {:ok, "bücher.de:8080"}
      assert Unicode.IDNA.host_to_display("аррӏе.com:443") == {:ok, "xn--80ak6aa92e.com:443"}

      assert Unicode.IDNA.host_to_display("рус.рф.", allowed_confusable_scripts: [:cyrillic]) ==
               {:ok, "рус.рф."}
    end

    test "returns IP addresses in canonical form" do
      assert Unicode.IDNA.host_to_display("[0:0::1]:4000") == {:ok, "[::1]:4000"}
      assert Unicode.IDNA.host_to_display("127.0.0.1") == {:ok, "127.0.0.1"}
    end

    test "returns the error host_to_ascii/2 returns" do
      assert Unicode.IDNA.host_to_display("bücher.de:65536") == {:error, :invalid_port}
      assert Unicode.IDNA.host_to_display(nil) == {:error, :invalid_input}

      assert Unicode.IDNA.host_to_display("[::1]", restriction_level: :bogus) ==
               {:error, :invalid_options}
    end
  end

  describe "round-trip" do
    test "ToASCII followed by ToUnicode returns the original label" do
      for label <- ["bücher", "münchen", "日本", "☃", "ascii"] do
        {:ok, ace} = Unicode.IDNA.to_ascii(label)
        assert {:ok, ^label} = Unicode.IDNA.to_unicode(ace)
      end
    end
  end

  describe "full-domain string input" do
    test "to_ascii/2 splits, processes each label, rejoins" do
      assert Unicode.IDNA.to_ascii("bücher.de") == {:ok, "xn--bcher-kva.de"}
      assert Unicode.IDNA.to_ascii("foo.bar.baz") == {:ok, "foo.bar.baz"}
      assert Unicode.IDNA.to_ascii("中文。中国") == {:ok, "xn--fiq228c.xn--fiqs8s"}
    end

    test "to_unicode/2 splits, processes each label, rejoins" do
      assert Unicode.IDNA.to_unicode("xn--bcher-kva.de") == {:ok, "bücher.de"}
      assert Unicode.IDNA.to_unicode("BÜCHER.DE") == {:ok, "bücher.de"}
    end

    test "alternate IDNA label separators are recognised" do
      # U+3002 (CJK), U+FF0E (fullwidth), U+FF61 (halfwidth) all separate labels.
      assert Unicode.IDNA.to_ascii("a。b．c｡d") == {:ok, "a.b.c.d"}
    end

    test "an empty interior label is rejected by VerifyDnsLength" do
      assert Unicode.IDNA.to_ascii("a..b") == {:error, :empty_label}
    end
  end

  describe "list-of-labels input" do
    test "to_ascii/2 returns a list when given a list" do
      assert Unicode.IDNA.to_ascii(["bücher", "de"]) == {:ok, ["xn--bcher-kva", "de"]}
      assert Unicode.IDNA.to_ascii(["foo", "bar", "baz"]) == {:ok, ["foo", "bar", "baz"]}
    end

    test "to_unicode/2 returns a list when given a list" do
      assert Unicode.IDNA.to_unicode(["xn--bcher-kva", "de"]) == {:ok, ["bücher", "de"]}
    end

    test "list and string forms produce equivalent results" do
      {:ok, ascii_string} = Unicode.IDNA.to_ascii("bücher.de")
      {:ok, ascii_list} = Unicode.IDNA.to_ascii(["bücher", "de"])
      assert ascii_string == Enum.join(ascii_list, ".")
    end

    test "errors propagate from any label" do
      assert Unicode.IDNA.to_ascii(["good", "not_valid"]) == {:error, :disallowed}
    end

    test "domain-level bidi check applies to lists too" do
      # Mixing an LTR label `0a` (digit-first) with an RTL label `א`
      # in a bidi domain triggers the RFC 5893 bidi rule (B1).
      assert Unicode.IDNA.to_ascii(["0a", "א"]) == {:error, :bidi}
    end
  end

  describe "Punycode RFC 3492 §7.1 vectors" do
    @rfc_3492_vectors [
      {"münchen", "mnchen-3ya"},
      {"bücher", "bcher-kva"},
      # (B) Chinese (simplified)
      {"他们为什么不说中文", "ihqwcrb4cv8a8dqg056pqjye"},
      # (C) Chinese (traditional)
      {"他們爲什麽不說中文", "ihqwctvzc91f659drss3x8bo0yb"},
      # (G) Japanese
      {"3年B組金八先生", "3B-ww4c5e180e575a65lsy2b"},
      # (J) Russian
      {"почемужеонинеговорятпорусски", "b1abfaaepdrnnbgefbadotcwatmq2g4l"}
    ]

    for {unicode, ace} <- @rfc_3492_vectors do
      test "encode: #{unicode}" do
        assert Unicode.IDNA.Punycode.encode(unquote(unicode)) == {:ok, unquote(ace)}
      end

      test "decode: #{ace}" do
        assert Unicode.IDNA.Punycode.decode(unquote(ace)) == {:ok, unquote(unicode)}
      end
    end

    test "encode and decode return :invalid_input for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Unicode.IDNA.Punycode.encode(input) == {:error, :invalid_input}, inspect(input)
        assert Unicode.IDNA.Punycode.decode(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end

  describe "bidi rule" do
    test "pure-LTR labels are not subject to the bidi rule" do
      assert Unicode.IDNA.Bidi.validate("hello") == :ok
    end

    test "mixed LTR with RTL is rejected" do
      # RTL label may not contain Latin letters (they are :l class).
      assert Unicode.IDNA.Bidi.validate("שabc") == {:error, :bidi}
    end

    test "well-formed RTL label is accepted" do
      assert Unicode.IDNA.Bidi.validate("שלום") == :ok
    end

    test "returns :invalid_input, or false, for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Unicode.IDNA.Bidi.validate(input) == {:error, :invalid_input}, inspect(input)

        assert Unicode.IDNA.Bidi.validate_in_bidi_domain(input) == {:error, :invalid_input},
               inspect(input)

        refute Unicode.IDNA.Bidi.bidi_label?(input), inspect(input)
      end
    end
  end

  describe "CONTEXTJ" do
    test "isolated ZWNJ is rejected" do
      assert Unicode.IDNA.Context.validate("a‌b") == {:error, :context}
    end

    test "isolated ZWJ is rejected" do
      assert Unicode.IDNA.Context.validate("a‍b") == {:error, :context}
    end

    test "label without join controls is accepted" do
      assert Unicode.IDNA.Context.validate("hello") == :ok
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Unicode.IDNA.Context.validate(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end
end
