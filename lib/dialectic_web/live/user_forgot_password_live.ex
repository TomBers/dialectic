defmodule DialecticWeb.UserForgotPasswordLive do
  use DialecticWeb, :live_view

  alias Dialectic.Accounts

  def render(assigns) do
    ~H"""
    <div class="mx-auto max-w-md px-6 py-14">
      <div class="rounded-2xl border border-line/70 bg-base-100 shadow-sm">
        <div class="border-b border-line px-6 py-5">
          <h1 class="text-xl font-semibold tracking-tight text-base-content">
            Forgot your password?
          </h1>
          <p class="mt-1 text-sm text-muted-content">
            We’ll send a password reset link to your inbox.
          </p>
        </div>

        <div class="px-6 py-6">
          <.simple_form for={@form} id="reset_password_form" phx-submit="send_email">
            <.input
              field={@form[:email]}
              type="email"
              label="Email"
              placeholder="you@example.com"
              required
            />

            <:actions>
              <.button
                phx-disable-with="Sending..."
                class="daisy-btn daisy-btn-primary w-full min-h-11"
              >
                Send reset link
              </.button>
            </:actions>
          </.simple_form>

          <div class="mt-6 flex items-center justify-between">
            <.link
              href={~p"/users/log_in"}
              class="text-sm font-semibold text-accent hover:text-accent"
            >
              Back to log in
            </.link>

            <.link
              href={~p"/users/register"}
              class="text-sm font-semibold text-base-content hover:text-base-content"
            >
              Create an account
            </.link>
          </div>
        </div>
      </div>
    </div>
    """
  end

  def mount(_params, _session, socket) do
    {:ok, assign(socket, form: to_form(%{}, as: "user"))}
  end

  def handle_event("send_email", %{"user" => %{"email" => email}}, socket) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_user_reset_password_instructions(
        user,
        &url(~p"/users/reset_password/#{&1}")
      )
    end

    info =
      "If your email is in our system, you will receive instructions to reset your password shortly."

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> redirect(to: ~p"/")}
  end
end
