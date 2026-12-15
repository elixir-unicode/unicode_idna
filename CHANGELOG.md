# Changelog

## [v0.4.0] — Unreleased

### Changed

* IDNA mapping, conformance and UTS #39 security data updated to Unicode 18.0.0, matching the `unicode` dependency. Passes all 6,394 `IdnaTestV2.txt` rows in each mode.

## [v0.3.0] — 2026-12-15

### Added

* `Unicode.IDNA.to_display/2` and `host_to_display/2` — show each label in Unicode only where UTS #39 finds it safe, and in `xn--` form where it could be mistaken for another. Options `:restriction_level` and `:allowed_confusable_scripts`.

* `Unicode.IDNA.Security` — UTS #39 `restriction_level/1`, `skeleton/1`, `confusable_with_latin?/1`, `mixed_numbers?/1` and `safe_label?/2`, from the bundled `IdentifierStatus.txt` and `confusables.txt`.

* `Unicode.IDNA.host_to_ascii/2` and `host_to_unicode/2` — convert a whole host (domain name or IP address, optional port and trailing root dot) as a `Host` header writes it. IPv6 is written as browsers write it, and a name ending in a number must be a strict IPv4 address.

### Changed

* Requires Elixir 1.17 or later and `unicode` 2.2 or later.

### Fixed

* Every public function returns an error instead of raising on input that is not a UTF-8 string or a proper list of them: `{:error, :invalid_input}`, or `false` from `valid_label?/2` and `Bidi.bidi_label?/1`.

* `to_ascii/2`, `to_unicode/2` and `valid_label?/2` refuse options that are not a keyword list of booleans with `{:error, :invalid_options}`; before, some raised and some non-boolean values were taken as `true`.

## [v0.2.0] — 2026-08-03

* Update `unicode` to `{:unicode, "~> 2.0"}`.

## [v0.1.0] — 2026-05-04

Initial release.

### Public API

* `Unicode.IDNA.to_ascii/2` and `Unicode.IDNA.to_unicode/2` — UTS #46 ToASCII and ToUnicode for a domain name, split on the IDNA label separators (`.`, `U+3002`, `U+FF0E`, `U+FF61`), or for a list of labels.

* `Unicode.IDNA.valid_label?/2` — predicate equivalent to a successful `to_ascii/2`.

* RFC 3492 Punycode primitives in `Unicode.IDNA.Punycode`: `encode/1` and `decode/1`.

* `Unicode.IDNA.Bidi.validate/1` and `validate_in_bidi_domain/1` for callers that want to apply the RFC 5893 bidi rule directly.

* `Unicode.IDNA.Context.validate/1` for the RFC 5892 Appendix A CONTEXTJ rules (ZWJ / ZWNJ).

### Options

`:transitional`, `:check_hyphens`, `:check_bidi`, `:check_joiners`, `:use_std3_ascii_rules`, `:verify_dns_length` — all default to modern-browser behaviour (non-transitional, all checks on).

### Conformance

Passes the full UTS #46 `IdnaTestV2.txt` conformance suite — 6,389 rows × 3 operations = 19,167 assertions, all green.

### Data sources

* `data/idna_mapping_table.txt` and `data/idna_test_v2.txt` are bundled at compile time; refresh with `mix unicode_idna.download`.

* `Bidi_Class` and `Joining_Type` are consumed from [`unicode ~> 1.22`](https://hex.pm/packages/unicode) via `Unicode.bidi_class/1` and `Unicode.joining_type/1`. Refresh those tables with `mix unicode.download` in that package.

* Built against [Unicode 17.0](https://www.unicode.org/versions/Unicode17.0.0/).
