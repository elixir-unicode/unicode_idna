defmodule Unicode.IDNA.DisplayTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.TestData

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

      for input <- TestData.invalid_inputs() do
        assert Unicode.IDNA.to_display(input) == {:error, :invalid_input}, inspect(input)
      end
    end

    test "returns :invalid_options for invalid options, display options included" do
      for options <-
            TestData.invalid_options() ++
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
end
