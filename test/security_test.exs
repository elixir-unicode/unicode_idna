defmodule Unicode.IDNA.SecurityTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.Security

  doctest Unicode.IDNA.Security

  @invalid_inputs [nil, :atom, 42, ["a"], <<0xFF>>, "a" <> <<0xC3>>]

  describe "restriction_level/1" do
    test "ASCII only" do
      assert Security.restriction_level("apple") == :ascii_only
      assert Security.restriction_level("a-1_b") == :ascii_only
      assert Security.restriction_level("") == :ascii_only
    end

    test "single script, counting characters common to many scripts" do
      for label <- ["bücher", "москва", "аррӏе", "ελλάδα", "שלום", "مثال", "東京", "á", "١٢٣"] do
        assert Security.restriction_level(label) == :single_script, label
      end
    end

    test "Japanese, Chinese with Bopomofo and Korean are single-script mixtures" do
      assert Security.restriction_level("ひらがなカタカナ漢字") == :single_script
      assert Security.restriction_level("한국어漢字") == :single_script
    end

    test "Latin with Han, Japanese or Korean is highly restrictive" do
      assert Security.restriction_level("東京tokyo") == :highly_restrictive
      assert Security.restriction_level("とうきょうtokyo") == :highly_restrictive
      assert Security.restriction_level("서울seoul") == :highly_restrictive
      assert Security.restriction_level("漢字abc") == :highly_restrictive
    end

    test "Latin with one other script that has no Latin look-alikes is moderately restrictive" do
      assert Security.restriction_level("abcא") == :moderately_restrictive
      assert Security.restriction_level("abcก") == :moderately_restrictive
    end

    test "Latin with Cyrillic or Greek is minimally restrictive" do
      assert Security.restriction_level("аpple") == :minimally_restrictive
      assert Security.restriction_level("abcδ") == :minimally_restrictive
    end

    test "a character outside the identifier profile is unrestricted" do
      assert Security.restriction_level("x‍y") == :unrestricted
      assert Security.restriction_level("Ꭺbc") == :unrestricted
      # Bopomofo is Limited_Use, not Allowed, in UTS #39 for Unicode 18.
      assert Security.restriction_level("ㄅㄆ漢abc") == :unrestricted
      assert Security.restriction_level("a!") == :unrestricted
      assert Security.restriction_level("͸") == :unrestricted
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- @invalid_inputs do
        assert Security.restriction_level(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end

  describe "skeleton/1" do
    test "maps look-alikes to the same skeleton" do
      assert Security.skeleton("аррӏе") == Security.skeleton("apple")
      assert Security.skeleton("раураӏ") == "paypal"
      assert Security.skeleton("ορο") == "opo"
    end

    test "removes default-ignorable code points" do
      assert Security.skeleton("ap­ple") == Security.skeleton("apple")
    end

    test "is in NFD" do
      assert Security.skeleton("bücher") == "bücher"
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- @invalid_inputs do
        assert Security.skeleton(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end

  describe "confusable_with_latin?/1" do
    test "true for a label in one other script that looks like ASCII" do
      for label <- ["аррӏе", "раураӏ", "рус", "сосо", "аѕѕ", "ορο", "١", "Ьӱсһег"] do
        assert Security.confusable_with_latin?(label), label
      end
    end

    test "false for a label whose skeleton is not ASCII" do
      for label <- ["москва", "рф", "апрель", "ελλάδα", "αβγ", "東京", "مثال"] do
        refute Security.confusable_with_latin?(label), label
      end
    end

    test "false for Latin labels, mixed-script labels and labels of common characters" do
      for label <- ["apple", "bücher", "аpple", "123", ""] do
        refute Security.confusable_with_latin?(label), label
      end
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- @invalid_inputs do
        assert Security.confusable_with_latin?(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end

  describe "mixed_numbers?/1" do
    test "true when digits come from more than one numbering system" do
      assert Security.mixed_numbers?("৪0")
      assert Security.mixed_numbers?("٣3")
    end

    test "false for one numbering system or none" do
      refute Security.mixed_numbers?("১২৩")
      refute Security.mixed_numbers?("a1b2")
      refute Security.mixed_numbers?("abc")
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- @invalid_inputs do
        assert Security.mixed_numbers?(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end

  describe "safe_label?/2" do
    test "ASCII labels are always safe" do
      assert Security.safe_label?("apple", restriction_level: :ascii_only)
      assert Security.safe_label?("a_b")
    end

    test "applies the restriction level, moderately restrictive by default" do
      assert Security.safe_label?("abcก")
      refute Security.safe_label?("abcก", restriction_level: :highly_restrictive)
      refute Security.safe_label?("abcδ")
      assert Security.safe_label?("abcδ", restriction_level: :minimally_restrictive)
      refute Security.safe_label?("x‍y", restriction_level: :minimally_restrictive)
      assert Security.safe_label?("x‍y", restriction_level: :unrestricted)
    end

    test "refuses mixed numbering systems" do
      refute Security.safe_label?("৪0")
    end

    test "refuses whole-script look-alikes unless their script is allowed" do
      refute Security.safe_label?("рус")
      assert Security.safe_label?("рус", allowed_confusable_scripts: [:cyrillic])
      refute Security.safe_label?("рус", allowed_confusable_scripts: [:greek])
      assert Security.safe_label?("москва")
    end

    test "false for invalid input or options" do
      for input <- @invalid_inputs do
        refute Security.safe_label?(input), inspect(input)
      end

      for options <- [
            nil,
            [:x],
            [restriction_level: :bogus],
            [allowed_confusable_scripts: :cyrillic],
            [allowed_confusable_scripts: ["cyrillic"]]
          ] do
        refute Security.safe_label?("bücher", options), inspect(options)
      end
    end
  end
end
