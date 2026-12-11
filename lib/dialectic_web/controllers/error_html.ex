defmodule DialecticWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.

  See config/config.exs.
  """
  use DialecticWeb, :html

  def render(template, _assigns) do
    assigns = %{message: Phoenix.Controller.status_message_from_template(template)}

    ~H"""
    <!DOCTYPE html>
    <html lang="en" data-theme="dim">
      <head>
        <meta charset="utf-8" />
        <meta name="color-scheme" content="dark" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>{@message}</title>
        <link rel="stylesheet" href={~p"/assets/app.css"} />
      </head>
      <body class="bg-base-200 text-base-content">
        <main id="error-page" class="mx-auto max-w-xl px-6 py-16">
          <h1 class="text-3xl font-semibold">{@message}</h1>
          <a id="error-home-link" href={~p"/"} class="daisy-btn daisy-btn-primary mt-6">
            Back to RationalGrid
          </a>
        </main>
      </body>
    </html>
    """
  end
end
