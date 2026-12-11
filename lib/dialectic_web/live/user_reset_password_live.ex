defmodule DialecticWeb.UserResetPasswordLive do
  use DialecticWeb, :live_view

  alias Dialectic.Accounts

  def render(assigns) do
    ~H"""
    <div class="mx-auto max-w-md px-6 py-14">
      <div class="rounded-2xl border border-line/70 bg-base-100 shadow-sm">
        <div class="border-b border-line px-6 py-5">
          <h1 class="text-xl font-semibold tracking-tight text-base-content">
            Reset password
          </h1>
          <p class="mt-1 text-sm text-muted-content">
            Choose a new password for your account.
          </p>
        </div>

        <div class="px-6 py-6">
          <.simple_form
            for={@form}
            id="reset_password_form"
            phx-submit="reset_password"
            phx-change="validate"
          >
            <.error :if={@form.errors != []}>
              Oops, something went wrong! Please check the errors below.
            </.error>

            <.input
              field={@form[:password]}
              type="password"
              label="New password"
              required
            />

            <.input
              field={@form[:password_confirmation]}
              type="password"
              label="Confirm new password"
              required
            />

            <:actions>
              <.button
                phx-disable-with="Resetting..."
                class="daisy-btn daisy-btn-primary w-full min-h-11"
              >
                Reset password
              </.button>
            </:actions>
          </.simple_form>

          <div class="mt-6 flex items-center justify-between">
            <.link
              id="reset-password-login-link"
              href={~p"/users/log_in"}
              class="text-sm font-semibold text-accent hover:text-accent"
            >
              Back to log in
            </.link>

            <.link
              id="reset-password-registration-link"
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

  def mount(params, _session, socket) do
    socket = assign_user_and_token(socket, params)

    form_source =
      case socket.assigns do
        %{user: user} ->
          Accounts.change_user_password(user)

        _ ->
          %{}
      end

    {:ok, assign_form(socket, form_source), temporary_assigns: [form: nil]}
  end

  # Do not log in the user after reset password to avoid a
  # leaked token giving the user access to the account.
  def handle_event("reset_password", %{"user" => user_params}, socket) do
    case Accounts.reset_user_password(socket.assigns.user, user_params) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:info, "Password reset successfully.")
         |> redirect(to: ~p"/users/log_in")}

      {:error, changeset} ->
        {:noreply, assign_form(socket, Map.put(changeset, :action, :insert))}
    end
  end

  def handle_event("validate", %{"user" => user_params}, socket) do
    changeset = Accounts.change_user_password(socket.assigns.user, user_params)
    {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
  end

  defp assign_user_and_token(socket, %{"token" => token}) do
    if user = Accounts.get_user_by_reset_password_token(token) do
      assign(socket, user: user, token: token)
    else
      socket
      |> put_flash(:error, "Reset password link is invalid or it has expired.")
      |> redirect(to: ~p"/")
    end
  end

  defp assign_form(socket, %{} = source) do
    assign(socket, :form, to_form(source, as: "user"))
  end
end
