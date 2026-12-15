defmodule Unicode.IDNA.TestData do
  @moduledoc false

  # Inputs and options every public function must refuse with an error
  # rather than raise on.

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

  def invalid_inputs do
    @invalid_inputs
  end

  def invalid_options do
    @invalid_options
  end
end
