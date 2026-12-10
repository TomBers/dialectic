defmodule Dialectic.Test.NoNetwork do
  @moduledoc false

  def run(%Req.Request{method: method, url: url}) do
    raise "Unexpected outbound HTTP request in tests: #{method} #{url.host}. Stub it with a Req plug."
  end

  def stream_text(_model, _context, _options) do
    raise "Unexpected outbound LLM stream in tests. Stub the configured LLM stream client."
  end
end
