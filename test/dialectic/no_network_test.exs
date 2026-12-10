defmodule Dialectic.NoNetworkTest do
  use ExUnit.Case, async: true

  test "unstubbed Req calls fail at the adapter" do
    assert_raise RuntimeError, ~r/Unexpected outbound HTTP request in tests/, fn ->
      Req.get("https://example.invalid")
    end
  end
end
