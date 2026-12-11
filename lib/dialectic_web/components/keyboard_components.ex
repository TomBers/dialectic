defmodule DialecticWeb.KeyboardComponents do
  use DialecticWeb, :html

  attr :key, :string, default: "Enter"
  attr :modifier, :string, values: ["primary", "alt", "none"], default: "primary"
  attr :shift, :boolean, default: false
  attr :dark, :boolean, default: false
  attr :prominent, :boolean, default: false
  attr :quiet, :boolean, default: false
  attr :always_visible, :boolean, default: false
  attr :class, :string, default: nil

  def shortcut_keycap(assigns) do
    assigns =
      assigns
      |> assign(
        :mac_keys,
        Enum.join(
          Enum.reject(
            [
              case assigns.modifier do
                "primary" -> "⌘"
                "alt" -> "⌥"
                "none" -> nil
              end,
              if(assigns.shift, do: "⇧"),
              if(assigns.key == "Enter", do: "↵", else: String.upcase(assigns.key))
            ],
            &is_nil/1
          ),
          " "
        )
      )
      |> assign(
        :other_keys,
        Enum.join(
          Enum.reject(
            [
              case assigns.modifier do
                "primary" -> "Ctrl"
                "alt" -> "Alt"
                "none" -> nil
              end,
              if(assigns.shift, do: "Shift"),
              if(assigns.key == "Enter", do: "Enter", else: String.upcase(assigns.key))
            ],
            &is_nil/1
          ),
          "+"
        )
      )

    ~H"""
    <kbd
      aria-hidden="true"
      class={
        @class ||
          [
            "ml-1 shrink-0 items-center font-mono font-medium leading-none",
            if(@always_visible, do: "inline-flex", else: "hidden md:inline-flex"),
            if(@quiet,
              do:
                "text-muted-content transition-colors group-hover/tool:text-base-content group-focus-visible/tool:text-base-content",
              else: "rounded border border-b-2 shadow-sm"
            ),
            if(@prominent,
              do: "h-7 gap-1 px-2 text-sm",
              else: "h-5 gap-0.5 px-1 text-[11px]"
            ),
            !@quiet &&
              if(@dark,
                do: "border-strong-line bg-neutral text-base-content",
                else: "border-line bg-base-100 text-base-content"
              )
          ]
      }
    >
      <span data-shortcut-label="mac">{@mac_keys}</span>
      <span data-shortcut-label="other">{@other_keys}</span>
    </kbd>
    """
  end
end
