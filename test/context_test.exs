defmodule Unicode.IDNA.ContextTest do
  use ExUnit.Case, async: true

  alias Unicode.IDNA.Context

  doctest Unicode.IDNA.Context

  describe "CONTEXTJ" do
    test "isolated ZWNJ is rejected" do
      assert Context.validate("a‌b") == {:error, :context}
    end

    test "isolated ZWJ is rejected" do
      assert Context.validate("a‍b") == {:error, :context}
    end

    test "label without join controls is accepted" do
      assert Context.validate("hello") == :ok
    end

    test "returns :invalid_input for anything but a UTF-8 string" do
      for input <- [nil, :atom, 123, ["a"], <<0xFF>>, "a" <> <<0xC3>>] do
        assert Context.validate(input) == {:error, :invalid_input}, inspect(input)
      end
    end
  end
end
