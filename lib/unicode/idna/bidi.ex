defmodule Unicode.IDNA.Bidi do
  @moduledoc """
  RFC 5893 *Right-to-Left Scripts for Internationalized Domain
  Names* — the IDNA 2008 bidi rule.

  A label is *Bidi* if it contains any character whose `Bidi_Class`
  is `R`, `AL` or `AN`. The bidi rule applies only to bidi labels;
  pure-LTR labels are unaffected.

  """

  alias Unicode.BidiClass

  # RFC 5893 §2: the Bidi_Class values allowed in, and at the end of,
  # an RTL label and an LTR label.
  @rtl_allowed [:r, :al, :an, :en, :es, :cs, :et, :on, :bn, :nsm]
  @rtl_end [:r, :al, :en, :an]
  @ltr_allowed [:l, :en, :es, :cs, :et, :on, :bn, :nsm]
  @ltr_end [:l, :en]

  @doc """
  Returns `true` if the label contains a right-to-left character
  and therefore must satisfy the bidi rule.

  ### Arguments

  * `label` is a `t:String.t/0` representing one domain label.

  ### Returns

  * `true` if `label` contains a character whose `Bidi_Class` is
    `R`, `AL` or `AN`.

  * `false` otherwise, including when `label` is not a binary or
    is not valid UTF-8.

  ### Examples

      iex> Unicode.IDNA.Bidi.bidi_label?("hello")
      false

      iex> Unicode.IDNA.Bidi.bidi_label?("שלום")
      true

  """
  @spec bidi_label?(term()) :: boolean
  def bidi_label?(label) when is_binary(label) do
    if String.valid?(label) do
      label
      |> String.to_charlist()
      |> Enum.any?(&rtl?/1)
    else
      false
    end
  end

  def bidi_label?(_label) do
    false
  end

  defp rtl?(codepoint) do
    BidiClass.bidi_class(codepoint) in [:r, :al, :an]
  end

  @doc """
  Validates a label against the RFC 5893 bidi rule.

  ### Arguments

  * `label` is a `t:String.t/0` representing one already-mapped
    domain label.

  ### Returns

  * `:ok` if the label satisfies the bidi rule (or is not a bidi
    label).

  * `{:error, :bidi}` if it does not.

  * `{:error, :invalid_input}` if `label` is not a binary or is not
    valid UTF-8.

  ### Examples

      iex> Unicode.IDNA.Bidi.validate("hello")
      :ok

      iex> Unicode.IDNA.Bidi.validate("שלום")
      :ok

      iex> Unicode.IDNA.Bidi.validate(nil)
      {:error, :invalid_input}

  """
  @spec validate(term()) :: :ok | {:error, :bidi | :invalid_input}
  def validate(label) when is_binary(label) do
    if String.valid?(label) do
      validate_codepoints(String.to_charlist(label))
    else
      {:error, :invalid_input}
    end
  end

  def validate(_label) do
    {:error, :invalid_input}
  end

  defp validate_codepoints(codepoints) do
    if Enum.any?(codepoints, &rtl?/1) do
      check_bidi(codepoints)
    else
      :ok
    end
  end

  @doc """
  Validates a label *as part of a bidi domain*.

  RFC 5893 §1.4 requires that, in a domain name containing at least
  one right-to-left label, every label — including LTR labels —
  satisfies the bidi rule. Use this function to enforce that
  whole-domain rule label-by-label; use `validate/1` for isolated
  labels that are not known to be part of a bidi domain.

  ### Arguments

  * `label` is a `t:String.t/0` representing one already-mapped
    domain label.

  ### Returns

  * `:ok` if the label satisfies the bidi rule, or is empty.

  * `{:error, :bidi}` if it does not.

  * `{:error, :invalid_input}` if `label` is not a binary or is not
    valid UTF-8.

  ### Examples

      iex> Unicode.IDNA.Bidi.validate_in_bidi_domain("hello")
      :ok

      iex> Unicode.IDNA.Bidi.validate_in_bidi_domain("0a")
      {:error, :bidi}

  """
  @spec validate_in_bidi_domain(term()) :: :ok | {:error, :bidi | :invalid_input}
  def validate_in_bidi_domain("") do
    :ok
  end

  def validate_in_bidi_domain(label) when is_binary(label) do
    if String.valid?(label) do
      check_bidi(String.to_charlist(label))
    else
      {:error, :invalid_input}
    end
  end

  def validate_in_bidi_domain(_label) do
    {:error, :invalid_input}
  end

  defp check_bidi([]), do: {:error, :bidi}

  defp check_bidi([first | _] = codepoints) do
    classes = Enum.map(codepoints, &BidiClass.bidi_class/1)
    first_class = BidiClass.bidi_class(first)

    cond do
      first_class in [:r, :al] -> check_rtl(classes)
      first_class == :l -> check_ltr(classes)
      true -> {:error, :bidi}
    end
  end

  defp check_rtl(classes) do
    if Enum.all?(classes, &(&1 in @rtl_allowed)) do
      check_rtl_end(trailing_non_nsm(classes), classes)
    else
      {:error, :bidi}
    end
  end

  defp check_rtl_end(end_class, classes) do
    cond do
      end_class not in @rtl_end -> {:error, :bidi}
      :en in classes and :an in classes -> {:error, :bidi}
      true -> :ok
    end
  end

  defp check_ltr(classes) do
    if Enum.all?(classes, &(&1 in @ltr_allowed)) and trailing_non_nsm(classes) in @ltr_end do
      :ok
    else
      {:error, :bidi}
    end
  end

  defp trailing_non_nsm(classes) do
    classes
    |> Enum.reverse()
    |> Enum.drop_while(&(&1 == :nsm))
    |> List.first()
  end
end
