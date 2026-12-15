# Unicode IDNA

Pure-Elixir implementation of [UTS #46](https://www.unicode.org/reports/tr46/) *Unicode IDNA Compatibility Processing*, with [RFC 3492](https://www.rfc-editor.org/rfc/rfc3492) Punycode encoding/decoding, the [RFC 5893](https://www.rfc-editor.org/rfc/rfc5893) bidi rule, and CONTEXTJ joiner rules from [RFC 5892](https://www.rfc-editor.org/rfc/rfc5892).

The library converts domain names between their Unicode and ASCII (Punycode `xn--` prefixed) representations and validates that each label conforms to IDNA 2008 as relaxed by UTS #46. It passes the full [`IdnaTestV2.txt`](https://www.unicode.org/Public/18.0.0/idna/IdnaTestV2.txt) conformance suite — 6,394 rows × 3 operations = 19,182 assertions — for Unicode 18.0.

## Features

* **UTS #46 processing** — `to_ascii/2` and `to_unicode/2` for a domain name or a list of labels, non-transitional by default as in modern browsers.

* **Whole hosts** — `host_to_ascii/2` and `host_to_unicode/2` for a `Host` header or URL authority, with IP literals in canonical form, a port and a trailing root dot.

* **Safe display** — `to_display/2` and `host_to_display/2` show a domain name in Unicode only where the UTS #39 checks browsers use find it safe, so a homograph spoof stays in `xn--` form.

* **UTS #39 checks** — restriction levels, confusable skeletons, whole-script confusables and mixed numbers in `Unicode.IDNA.Security`.

* **Never raises** — invalid input or options return `{:error, :invalid_input}` or `{:error, :invalid_options}`.

* **Conformance** — passes the full UTS #46 conformance suite.

## Supported Elixir and OTP versions

`unicode_idna` supports **Elixir 1.17** and later on **OTP 26** and later.

## Installation

```elixir
def deps do
  [
    {:unicode_idna, "~> 0.3"}
  ]
end
```

## Quick start

`Unicode.IDNA.to_ascii/2` and `Unicode.IDNA.to_unicode/2` accept either a full domain name as a `String.t` or a list of labels. The return value mirrors the input shape: a string in returns a string out (labels are rejoined with `.`); a list in returns the list of processed labels.

```elixir
# String in / string out — full domain
iex> Unicode.IDNA.to_ascii("bücher.de")
{:ok, "xn--bcher-kva.de"}

iex> Unicode.IDNA.to_unicode("xn--bcher-kva.de")
{:ok, "bücher.de"}

# Alternate IDNA label separators are recognised
iex> Unicode.IDNA.to_ascii("中文。中国")
{:ok, "xn--fiq228c.xn--fiqs8s"}

# List in / list out — already-split labels
iex> Unicode.IDNA.to_ascii(["bücher", "de"])
{:ok, ["xn--bcher-kva", "de"]}

iex> Unicode.IDNA.to_unicode(["xn--bcher-kva", "de"])
{:ok, ["bücher", "de"]}

# Errors
iex> Unicode.IDNA.to_ascii("not_valid")
{:error, :disallowed}

iex> Unicode.IDNA.to_ascii("not_valid", use_std3_ascii_rules: false)
{:ok, "not_valid"}
```

`Unicode.IDNA.host_to_ascii/2` and `Unicode.IDNA.host_to_unicode/2` take a host as a `Host` header or a URL's authority writes it. IP addresses are returned in canonical form, a port and a trailing root dot are kept, and a name ending in a number must be a valid IPv4 address.

```elixir
iex> Unicode.IDNA.host_to_ascii("Bücher.de:8080")
{:ok, "xn--bcher-kva.de:8080"}

iex> Unicode.IDNA.host_to_ascii("[0:0:0:0:0:0:0:1]:4000")
{:ok, "[::1]:4000"}

iex> Unicode.IDNA.host_to_ascii("1.2.3.256")
{:error, :invalid_ip_address}

iex> Unicode.IDNA.host_to_unicode("xn--bcher-kva.de.")
{:ok, "bücher.de."}
```

## Showing a domain name to a person

`Unicode.IDNA.to_unicode/2` returns any valid label in Unicode, including one built to look like another. `Unicode.IDNA.to_display/2` and `Unicode.IDNA.host_to_display/2` apply the [UTS #39](https://www.unicode.org/reports/tr39/) checks browsers use and leave a label that fails them in its `xn--` form, so a spoof does not read as the name it imitates. Store and compare the ASCII form; use the display form only to show it.

```elixir
iex> Unicode.IDNA.to_display("xn--bcher-kva.de")
{:ok, "bücher.de"}

# A Cyrillic "а" among Latin letters
iex> Unicode.IDNA.to_display("аpple.com")
{:ok, "xn--pple-43d.com"}

# Written wholly in Cyrillic letters that look like "apple"
iex> Unicode.IDNA.host_to_display("аррӏе.com:443")
{:ok, "xn--80ak6aa92e.com:443"}

# Genuine words whose letters all have ASCII look-alikes can be allowed by script
iex> Unicode.IDNA.to_display("рус.рф", allowed_confusable_scripts: [:cyrillic])
{:ok, "рус.рф"}
```

The checks are the UTS #39 restriction level (moderately restrictive by default, as in Firefox), the whole-script-confusable test against ASCII, and the mixed-number test; `Unicode.IDNA.Security` exposes each of them. Labels containing a zero-width joiner or non-joiner are shown in `xn--` form, because UTS #39 leaves those characters out of the identifier profile.

## Public API

* `Unicode.IDNA.to_ascii/2` — UTS #46 ToASCII. Accepts a `t:String.t/0` or a list of label strings; returns the same shape.

* `Unicode.IDNA.to_unicode/2` — UTS #46 ToUnicode, with the same dual-shape semantics.

* `Unicode.IDNA.host_to_ascii/2` and `Unicode.IDNA.host_to_unicode/2` — the same conversions for a whole host: a domain name or an IP address, with an optional port and trailing root dot.

* `Unicode.IDNA.to_display/2` and `Unicode.IDNA.host_to_display/2` — the form of a domain name or host to show to a person: Unicode where that is safe, `xn--` where a label could be mistaken for another.

* `Unicode.IDNA.Security` — the UTS #39 checks behind them: `restriction_level/1`, `skeleton/1`, `confusable_with_latin?/1`, `mixed_numbers?/1` and `safe_label?/2`.

* `Unicode.IDNA.valid_label?/2` — predicate for a single label, equivalent to `match?({:ok, _}, to_ascii([label], options))`.

* `Unicode.IDNA.Punycode.encode/1` and `Unicode.IDNA.Punycode.decode/1` — RFC 3492 primitives.

* `Unicode.IDNA.Bidi.validate/1` and `validate_in_bidi_domain/1` — RFC 5893 bidi rule.

* `Unicode.IDNA.Context.validate/1` — RFC 5892 Appendix A CONTEXTJ rules for ZWJ / ZWNJ.

## Options

| Option | Default | Meaning |
|---|---|---|
| `:transitional` | `false` | UTS #46 transitional vs. non-transitional processing. The default `false` matches modern browsers (Chrome, Firefox, Safari). |
| `:check_hyphens` | `true` | Reject leading/trailing hyphens and `--` at positions 3–4 (the latter is suppressed for labels that came from a Punycode-decoded ACE form). |
| `:check_bidi` | `true` | If any label contains a right-to-left character, every label in the domain must satisfy the RFC 5893 bidi rule. |
| `:check_joiners` | `true` | Labels containing ZWJ (U+200D) or ZWNJ (U+200C) must satisfy the CONTEXTJ rules of RFC 5892 Appendix A. |
| `:use_std3_ascii_rules` | `true` | Restrict ASCII characters in a label to letters, digits and hyphen. Set `false` to allow `_` and other STD3-disallowed ASCII (e.g. for Twitter-style permissive subdomain rules). |
| `:verify_dns_length` | `true` | Reject empty labels, labels longer than 63 octets, and full domains longer than 253 octets per RFC 1035. |

`to_display/2` and `host_to_display/2` also take `:restriction_level` (default `:moderately_restrictive`) and `:allowed_confusable_scripts` (default `[]`), described in `Unicode.IDNA.to_display/2`.

## Refreshing Unicode data

```bash
mix unicode_idna.download
```

This refreshes `data/idna_mapping_table.txt` and `data/idna_test_v2.txt` (the conformance vectors) from UTS #46, and `data/identifier_status.txt` and `data/confusables.txt` from UTS #39, all from `unicode.org`. The bundled files are committed to source control; the task exists to make version bumps reproducible.

## Documentation

* **[Unicode.IDNA](https://hexdocs.pm/unicode_idna/Unicode.IDNA.html)** — the conversion functions and their options.

* **[Unicode.IDNA.Security](https://hexdocs.pm/unicode_idna/Unicode.IDNA.Security.html)** — the UTS #39 checks.

Full documentation is on [HexDocs](https://hexdocs.pm/unicode_idna).

## License

`unicode_idna` is licensed under the Apache License 2.0, and the bundled Unicode data under the Unicode License v3. See [LICENSE.md](https://github.com/elixir-unicode/unicode_idna/blob/v0.3.0/LICENSE.md).
