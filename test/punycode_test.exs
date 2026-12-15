defmodule Unicode.IDNA.PunycodeTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.Punycode

  doctest Unicode.IDNA.Punycode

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
        assert Punycode.encode(unquote(unicode)) == {:ok, unquote(ace)}
      end

      test "decode: #{ace}" do
        assert Punycode.decode(unquote(ace)) == {:ok, unquote(unicode)}
      end
    end

    test "encode and decode return :invalid_input for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Punycode.encode(input) == {:error, :invalid_input}, inspect(input)
        assert Punycode.decode(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end
end
