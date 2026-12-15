defmodule Unicode.IDNA.Security do
  @moduledoc """
  [UTS #39](https://www.unicode.org/reports/tr39/) *Unicode Security Mechanisms* for domain labels: the checks that decide whether a label is safe to show to a person in Unicode, or should be shown in its ASCII (`xn--`) form because it could be mistaken for another.

  UTS #46 processing (`Unicode.IDNA.to_ascii/2`) says whether a label is *valid*. A valid label can still be a spoof: `аpple` with a Cyrillic `а` is a valid label that looks like `apple`. This module provides the two UTS #39 tests that browsers apply before showing a label in Unicode:

  * `restriction_level/1` — the §5.2 restriction level, from the label's characters and the scripts they belong to. It catches labels that mix scripts in a way no real word does, such as Latin with Cyrillic.

  * `confusable_with_latin?/1` — the §4 whole-script-confusable test against Latin, from the label's skeleton (`skeleton/1`). It catches labels written wholly in another script whose letters all look Latin, such as `аррӏе` written in Cyrillic.

  `mixed_numbers?/1` adds the §5.3 test for digits from more than one numbering system.

  `Unicode.IDNA.to_display/2` and `Unicode.IDNA.host_to_display/2` combine them into the form to show. Most callers want those functions; the ones here are for callers applying a policy of their own.

  The data are the UTS #39 `IdentifierStatus.txt` and `confusables.txt` files for the Unicode version of the IDNA mapping table, and the `Script_Extensions` property from the `unicode` package.

  """

  alias Unicode.GeneralCategory
  alias Unicode.IDNA.Utils
  alias Unicode.NumericValue
  alias Unicode.ScriptExtensions

  @typedoc """
  A UTS #39 §5.2 restriction level, from most to least restrictive.
  """
  @type restriction_level ::
          :ascii_only
          | :single_script
          | :highly_restrictive
          | :moderately_restrictive
          | :minimally_restrictive
          | :unrestricted

  @restriction_levels [
    :ascii_only,
    :single_script,
    :highly_restrictive,
    :moderately_restrictive,
    :minimally_restrictive,
    :unrestricted
  ]

  # The script sets that UTS #39 §5.1 adds to a character's
  # Script_Extensions so that the scripts written together in Japanese,
  # Chinese with Bopomofo, and Korean resolve to one script.
  @augmented_scripts %{
    han: [:hanb, :jpan, :kore],
    hiragana: [:jpan],
    katakana: [:jpan],
    hangul: [:kore],
    bopomofo: [:hanb]
  }

  # Scripts with letters that look like Latin letters, which
  # §5.2 Moderately Restrictive does not allow beside Latin. Cherokee is
  # excluded as ICU excludes it.
  @latin_lookalike_scripts [:cyrillic, :greek, :cherokee]

  @default_restriction_level :moderately_restrictive

  # UTS #39 confusable prototypes: source code point => prototype.
  @prototypes Utils.confusables()

  @doc """
  Returns the list of restriction levels, from most to least restrictive.

  ### Returns

  * A list of `t:restriction_level/0` atoms.

  ### Example

      iex> Unicode.IDNA.Security.restriction_levels()
      [:ascii_only, :single_script, :highly_restrictive, :moderately_restrictive,
       :minimally_restrictive, :unrestricted]

  """
  @spec restriction_levels() :: [restriction_level(), ...]
  def restriction_levels do
    @restriction_levels
  end

  @doc """
  Returns the UTS #39 §5.2 restriction level of a string.

  The levels are, from most to least restrictive:

  * `:ascii_only` — every character is ASCII.

  * `:single_script` — every character is in the identifier profile (`Identifier_Status=Allowed`) and all belong to one script, counting characters such as digits and combining marks that are used with many scripts as belonging to each of them.

  * `:highly_restrictive` — as `:single_script`, or Latin mixed only with Han, Hiragana and Katakana (Japanese), Han and Bopomofo, or Han and Hangul (Korean).

  * `:moderately_restrictive` — as `:highly_restrictive`, or Latin mixed with one other script that is not Cyrillic, Greek or Cherokee.

  * `:minimally_restrictive` — every character is in the identifier profile, in any mixture of scripts.

  * `:unrestricted` — some character is not in the identifier profile.

  The levels follow ICU's implementation of UTS #39, which browsers use.

  ### Arguments

  * `string` is a `t:String.t/0`, usually one domain label in its Unicode form.

  ### Returns

  * A `t:restriction_level/0`, or

  * `{:error, :invalid_input}` if `string` is not a valid UTF-8 string.

  ### Examples

      iex> Unicode.IDNA.Security.restriction_level("apple")
      :ascii_only

      iex> Unicode.IDNA.Security.restriction_level("bücher")
      :single_script

      iex> Unicode.IDNA.Security.restriction_level("東京tokyo")
      :highly_restrictive

      iex> Unicode.IDNA.Security.restriction_level("аpple")
      :minimally_restrictive

  """
  @spec restriction_level(term()) :: restriction_level() | {:error, :invalid_input}
  def restriction_level(string) when is_binary(string) do
    if String.valid?(string) do
      string
      |> String.to_charlist()
      |> level()
    else
      {:error, :invalid_input}
    end
  end

  def restriction_level(_string) do
    {:error, :invalid_input}
  end

  @doc """
  Returns whether a domain label is safe to show in Unicode.

  An ASCII label is always safe. Any other label is safe when:

  * its restriction level (`restriction_level/1`) is no less restrictive than the `:restriction_level` option,

  * it does not mix numbering systems (`mixed_numbers?/1`), and

  * it is not a whole-script look-alike of an ASCII string (`confusable_with_latin?/1`), unless it is written in one of the `:allowed_confusable_scripts`.

  This is the policy `Unicode.IDNA.to_display/2` applies to each label.

  ### Arguments

  * `label` is a `t:String.t/0` holding one domain label in its Unicode form, as `Unicode.IDNA.to_unicode/2` returns it.

  * `options` is a keyword list of options.

  ### Options

  * `:restriction_level` is the least restrictive `t:restriction_level/0` a label may have and still be shown in Unicode. The default, `:moderately_restrictive`, allows a single script, or Latin with one other script that is not Cyrillic, Greek or Cherokee, as Firefox does.

  * `:allowed_confusable_scripts` is a list of script atoms, such as `[:cyrillic]`, whose whole-script look-alikes of ASCII strings are still shown in Unicode. The default is `[]`. A site whose names are in Russian, under `.рф`, might allow `:cyrillic`, so that `рус` is shown as written.

  ### Returns

  * `true` if the label is safe to show in Unicode.

  * `false` if it is not, or if `label` is not a valid UTF-8 string or `options` is invalid.

  ### Examples

      iex> Unicode.IDNA.Security.safe_label?("bücher")
      true

      iex> Unicode.IDNA.Security.safe_label?("аpple")
      false

      iex> Unicode.IDNA.Security.safe_label?("рус")
      false

      iex> Unicode.IDNA.Security.safe_label?("рус", allowed_confusable_scripts: [:cyrillic])
      true

  """
  @spec safe_label?(term(), Keyword.t()) :: boolean()
  def safe_label?(label, options \\ [])

  def safe_label?(label, options) when is_binary(label) do
    with true <- String.valid?(label),
         {:ok, maximum_level, allowed_scripts} <- display_options(options) do
      label
      |> String.to_charlist()
      |> safe_codepoints?(maximum_level, allowed_scripts)
    end
  end

  def safe_label?(_label, _options) do
    false
  end

  @doc """
  Returns the UTS #39 §4 skeleton of a string.

  Two strings that look alike have the same skeleton. The skeleton is the NFD form of the string with its default-ignorable code points removed, each character replaced by its prototype from `confusables.txt`, and NFD applied again. It is meant for comparison, not for display.

  ### Arguments

  * `string` is a `t:String.t/0`.

  ### Returns

  * The skeleton as a `t:String.t/0`, or

  * `{:error, :invalid_input}` if `string` is not a valid UTF-8 string.

  ### Examples

      iex> Unicode.IDNA.Security.skeleton("аррӏе")
      "apple"

      iex> Unicode.IDNA.Security.skeleton("paypal") == Unicode.IDNA.Security.skeleton("раураӏ")
      true

  """
  @spec skeleton(term()) :: String.t() | {:error, :invalid_input}
  def skeleton(string) when is_binary(string) do
    if String.valid?(string) do
      string
      |> String.to_charlist()
      |> skeleton_codepoints()
      |> List.to_string()
    else
      {:error, :invalid_input}
    end
  end

  def skeleton(_string) do
    {:error, :invalid_input}
  end

  @doc """
  Returns whether a string is written wholly in one script other than Latin, yet looks like a string written in Latin.

  This is the UTS #39 §4 *whole-script confusable* test against Latin: the string's characters all belong to one script that is not Latin, and every base character of its skeleton (`skeleton/1`) is an ASCII letter, digit or hyphen, with or without combining marks. `аррӏе`, written in Cyrillic, looks like `apple`; so do genuine words whose letters all have ASCII look-alikes, such as the Russian `рус`. A string that mixes scripts is not whole-script confusable; `restriction_level/1` is the test for it.

  The skeleton's base characters must be ASCII, not merely Latin, because `confusables.txt` gives several letters a Latin phonetic letter as their prototype: the skeleton of `москва` is `ʍoc8ʙa`, which reads as no Latin word.

  ### Arguments

  * `string` is a `t:String.t/0`, usually one domain label in its Unicode form.

  ### Returns

  * `true` or `false`, or

  * `{:error, :invalid_input}` if `string` is not a valid UTF-8 string.

  ### Examples

      iex> Unicode.IDNA.Security.confusable_with_latin?("аррӏе")
      true

      iex> Unicode.IDNA.Security.confusable_with_latin?("москва")
      false

      iex> Unicode.IDNA.Security.confusable_with_latin?("apple")
      false

  """
  @spec confusable_with_latin?(term()) :: boolean() | {:error, :invalid_input}
  def confusable_with_latin?(string) when is_binary(string) do
    if String.valid?(string) do
      string
      |> String.to_charlist()
      |> whole_script_latin_confusable?()
    else
      {:error, :invalid_input}
    end
  end

  def confusable_with_latin?(_string) do
    {:error, :invalid_input}
  end

  @doc """
  Returns whether a string has decimal digits from more than one numbering system.

  This is the UTS #39 §5.3 mixed-number test: `"৪0"` mixes a Bengali four, which looks like an `8`, with an ASCII zero.

  ### Arguments

  * `string` is a `t:String.t/0`.

  ### Returns

  * `true` or `false`, or

  * `{:error, :invalid_input}` if `string` is not a valid UTF-8 string.

  ### Examples

      iex> Unicode.IDNA.Security.mixed_numbers?("৪0")
      true

      iex> Unicode.IDNA.Security.mixed_numbers?("১২৩")
      false

  """
  @spec mixed_numbers?(term()) :: boolean() | {:error, :invalid_input}
  def mixed_numbers?(string) when is_binary(string) do
    if String.valid?(string) do
      string
      |> String.to_charlist()
      |> numbering_systems()
      |> length()
      |> Kernel.>(1)
    else
      {:error, :invalid_input}
    end
  end

  def mixed_numbers?(_string) do
    {:error, :invalid_input}
  end

  ## Display policy

  defp display_options(options) do
    if Keyword.keyword?(options) do
      level = Keyword.get(options, :restriction_level, @default_restriction_level)
      scripts = Keyword.get(options, :allowed_confusable_scripts, [])
      checked_display_options(level, scripts)
    else
      false
    end
  end

  defp checked_display_options(level, scripts) do
    if level in @restriction_levels and atom_list?(scripts) do
      {:ok, level, scripts}
    else
      false
    end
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

  defp safe_codepoints?(codepoints, maximum_level, allowed_scripts) do
    Enum.all?(codepoints, &(&1 < 0x80)) or
      (level_within?(level(codepoints), maximum_level) and
         length(numbering_systems(codepoints)) < 2 and
         not unallowed_confusable?(codepoints, allowed_scripts))
  end

  defp level_within?(level, maximum_level) do
    level_index(level) <= level_index(maximum_level)
  end

  defp level_index(level) do
    Enum.find_index(@restriction_levels, &(&1 == level))
  end

  defp unallowed_confusable?(codepoints, allowed_scripts) do
    whole_script_latin_confusable?(codepoints) and
      not allowed_script?(resolved_script_set(codepoints), allowed_scripts)
  end

  defp allowed_script?(scripts, allowed_scripts) when is_list(scripts) do
    Enum.any?(scripts, &(&1 in allowed_scripts))
  end

  defp allowed_script?(_all_scripts, _allowed_scripts) do
    false
  end

  ## Skeleton and confusables

  defp skeleton_codepoints(codepoints) do
    codepoints
    |> List.to_string()
    |> :unicode.characters_to_nfd_list()
    |> Enum.reject(&default_ignorable?/1)
    |> Enum.flat_map(&Map.get(@prototypes, &1, [&1]))
    |> :unicode.characters_to_nfd_list()
  end

  defp default_ignorable?(codepoint) do
    :default_ignorable_code_point in Unicode.Property.properties(codepoint)
  end

  defp whole_script_latin_confusable?(codepoints) do
    case resolved_script_set(codepoints) do
      :all ->
        false

      [] ->
        false

      scripts ->
        not latin?(scripts) and ascii_lookalike?(skeleton_codepoints(codepoints))
    end
  end

  # Every base character is ASCII; combining marks may sit on them.
  defp ascii_lookalike?(skeleton) do
    Enum.any?(skeleton, &(&1 < 0x80)) and Enum.all?(skeleton, &ascii_or_mark?/1)
  end

  defp ascii_or_mark?(codepoint) when codepoint < 0x80 do
    true
  end

  defp ascii_or_mark?(codepoint) do
    GeneralCategory.category(codepoint) in [:Mn, :Mc, :Me]
  end

  # The code point of the zero of each decimal digit's numbering system.
  defp numbering_systems(codepoints) do
    codepoints
    |> Enum.filter(&(GeneralCategory.category(&1) == :Nd))
    |> Enum.map(&(&1 - NumericValue.numeric_value(&1)))
    |> Enum.uniq()
  end

  ## Restriction level

  defp level(codepoints) do
    cond do
      not Enum.all?(codepoints, &allowed?/1) -> :unrestricted
      Enum.all?(codepoints, &(&1 < 0x80)) -> :ascii_only
      resolved_script_set(codepoints) != [] -> :single_script
      true -> mixed_level(resolved_script_set_without_latin(codepoints))
    end
  end

  # The resolved set of the characters that are not Latin decides how
  # restrictive a mixture with Latin is.
  defp mixed_level(:all) do
    :single_script
  end

  defp mixed_level(without_latin) do
    cond do
      Enum.any?([:jpan, :hanb, :kore], &(&1 in without_latin)) -> :highly_restrictive
      moderate?(without_latin) -> :moderately_restrictive
      true -> :minimally_restrictive
    end
  end

  defp moderate?([]) do
    false
  end

  defp moderate?(without_latin) do
    not Enum.any?(@latin_lookalike_scripts, &(&1 in without_latin))
  end

  # UTS #39 §5.1 resolved script set: the intersection of the augmented
  # script sets of every character. `:all` stands for the set of every
  # script, which a string of Common and Inherited characters resolves
  # to. An empty list means the string mixes scripts.
  defp resolved_script_set(codepoints) do
    Enum.reduce(codepoints, :all, &intersect(augmented_script_set(&1), &2))
  end

  defp resolved_script_set_without_latin(codepoints) do
    codepoints
    |> Enum.map(&augmented_script_set/1)
    |> Enum.reject(&latin?/1)
    |> Enum.reduce(:all, &intersect/2)
  end

  defp latin?(:all) do
    true
  end

  defp latin?(scripts) do
    :latin in scripts
  end

  defp intersect(:all, scripts) do
    scripts
  end

  defp intersect(scripts, :all) do
    scripts
  end

  defp intersect(scripts, other_scripts) do
    Enum.filter(scripts, &(&1 in other_scripts))
  end

  defp augmented_script_set(codepoint) do
    case ScriptExtensions.script_extensions(codepoint) do
      [:common] -> :all
      [:inherited] -> :all
      scripts -> Enum.flat_map(scripts, &[&1 | Map.get(@augmented_scripts, &1, [])])
    end
  end

  ## Data

  for {first, last} <- Utils.identifier_allowed() do
    if first == last do
      defp allowed?(unquote(first)) do
        true
      end
    else
      defp allowed?(codepoint) when codepoint in unquote(first)..unquote(last) do
        true
      end
    end
  end

  defp allowed?(_codepoint) do
    false
  end
end
