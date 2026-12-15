defmodule Unicode.IDNA.BidiTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.Bidi

  doctest Unicode.IDNA.Bidi

  describe "bidi rule" do
    test "pure-LTR labels are not subject to the bidi rule" do
      assert Bidi.validate("hello") == :ok
    end

    test "mixed LTR with RTL is rejected" do
      # RTL label may not contain Latin letters (they are :l class).
      assert Bidi.validate("שabc") == {:error, :bidi}
    end

    test "well-formed RTL label is accepted" do
      assert Bidi.validate("שלום") == :ok
    end

    test "returns :invalid_input, or false, for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Bidi.validate(input) == {:error, :invalid_input}, inspect(input)

        assert Bidi.validate_in_bidi_domain(input) == {:error, :invalid_input},
               inspect(input)

        refute Bidi.bidi_label?(input), inspect(input)
      end
    end
  end
end
