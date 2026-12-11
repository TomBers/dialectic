defmodule DialecticWeb.ErrorHTMLTest do
  use DialecticWeb.ConnCase, async: true

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template

  test "renders 404.html" do
    document = error_document("404")

    assert LazyHTML.query(document, "html[data-theme='dim'] #error-page h1")
           |> LazyHTML.text() == "Not Found"

    assert LazyHTML.query(document, "#error-home-link") |> LazyHTML.attribute("href") == ["/"]
  end

  test "renders 500.html" do
    document = error_document("500")

    assert LazyHTML.query(document, "html[data-theme='dim'] #error-page h1")
           |> LazyHTML.text() == "Internal Server Error"
  end

  defp error_document(status) do
    DialecticWeb.ErrorHTML
    |> render_to_string(status, "html", [])
    |> LazyHTML.from_document()
  end
end
