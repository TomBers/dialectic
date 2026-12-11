defmodule Dialectic.Test.LLMGenerator do
  @moduledoc false

  def generate(prompt, opts) do
    if test_pid = Application.get_env(:dialectic, :llm_generator_test_pid) do
      send(test_pid, {:llm_generate, self(), prompt, opts})

      receive do
        {:complete_llm_request, ^test_pid} -> :ok
      after
        1_000 -> :ok
      end
    end

    {:error, :test_request_complete}
  end
end
