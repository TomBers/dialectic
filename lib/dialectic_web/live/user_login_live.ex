defmodule DialecticWeb.UserLoginLive do
  use DialecticWeb, :live_view

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div id="login-page" class="bg-base-300 px-5 py-8 sm:px-8 sm:py-12">
        <section class="mx-auto max-w-lg rounded-lg border border-line bg-base-100 px-5 py-7 sm:px-8 sm:py-9">
          <.link
            id="login-home-link"
            navigate={~p"/"}
            class="mb-5 inline-flex min-h-11 items-center gap-2 rounded focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          >
            <img src={~p"/images/brandmark.svg"} alt="" width="28" height="28" class="h-7 w-7" />
            <span class="font-semibold text-base-content">RationalGrid</span>
          </.link>
          <div class="border-b border-line pb-5">
            <h1 class="text-3xl font-semibold tracking-tight text-base-content">
              Log in to RationalGrid
            </h1>

            <p class="mt-1 text-sm text-muted-content">
              Don’t have an account?
              <.link
                id="login-sign-up-link"
                navigate={~p"/users/register"}
                class="font-semibold text-primary hover:text-primary"
              >
                Sign up
              </.link>
            </p>
          </div>

          <div class="pt-5">
            <.simple_form
              for={@form}
              id="login_form"
              action={~p"/users/log_in"}
              phx-update="ignore"
              data-analytics-event="login_form_submitted"
              data-analytics-location="login_page"
            >
              <.input
                field={@form[:email]}
                type="email"
                label="Email"
                autocomplete="username"
                required
              />

              <div class="relative" data-password-wrapper>
                <.input
                  field={@form[:password]}
                  type="password"
                  label="Password"
                  autocomplete="current-password"
                  required
                />
                <button
                  type="button"
                  id="login-password-toggle"
                  phx-hook="PasswordToggle"
                  phx-update="ignore"
                  class="daisy-btn daisy-btn-ghost h-auto absolute right-3 top-[2.35rem] text-muted-content hover:text-muted-content transition-colors focus:outline-hidden focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2 focus-visible:ring-offset-base-100 rounded-full"
                  aria-label="Show password"
                  aria-pressed="false"
                >
                  <span data-eye-open>
                    <.icon name="hero-eye" class="w-5 h-5" />
                  </span>
                  <span data-eye-slash class="hidden">
                    <.icon name="hero-eye-slash" class="w-5 h-5" />
                  </span>
                </button>
              </div>

              <:actions>
                <div class="flex items-center justify-between gap-4 w-full">
                  <.input field={@form[:remember_me]} type="checkbox" label="Keep me logged in" />

                  <.link
                    id="login-forgot-password-link"
                    href={~p"/users/reset_password"}
                    class="text-sm font-semibold text-primary hover:text-primary"
                  >
                    Forgot password?
                  </.link>
                </div>
              </:actions>

              <:actions>
                <.button
                  phx-disable-with="Logging in..."
                  class="daisy-btn daisy-btn-primary w-full min-h-11"
                >
                  Log in
                </.button>
              </:actions>
            </.simple_form>

            <div class="relative my-6">
              <div class="absolute inset-0 flex items-center" aria-hidden="true">
                <div class="w-full border-t border-line"></div>
              </div>
              <div class="relative flex justify-center text-sm font-medium leading-6">
                <span class="bg-base-100 px-4 text-muted-content">Or continue with</span>
              </div>
            </div>

            <div>
              <a
                id="login-google-link"
                href={~p"/auth/google"}
                data-analytics-event="login_google_clicked"
                data-analytics-location="login_page"
                class="flex w-full items-center justify-center gap-3 rounded-xl bg-base-100 px-4 py-3 text-sm font-semibold text-base-content shadow-sm ring-1 ring-inset ring-line hover:bg-base-200 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
              >
                <svg class="h-5 w-5" viewBox="0 0 24 24" aria-hidden="true">
                  <path
                    d="M12.0003 4.75C13.7703 4.75 15.3553 5.36002 16.6053 6.54998L20.0303 3.125C17.9502 1.19 15.2353 0 12.0003 0C7.31028 0 3.25527 2.69 1.28027 6.60998L5.27028 9.70498C6.21525 6.86002 8.87028 4.75 12.0003 4.75Z"
                    fill="#EA4335"
                  />
                  <path
                    d="M23.49 12.275C23.49 11.49 23.415 10.73 23.3 10H12V14.51H18.47C18.18 15.99 17.34 17.25 16.08 18.1L19.945 21.1C22.2 19.01 23.49 15.92 23.49 12.275Z"
                    fill="#4285F4"
                  />
                  <path
                    d="M5.26498 14.2949C5.02498 13.5699 4.88501 12.7999 4.88501 11.9999C4.88501 11.1999 5.01998 10.4299 5.26498 9.7049L1.275 6.60986C0.46 8.22986 0 10.0599 0 11.9999C0 13.9399 0.46 15.7699 1.28 17.3899L5.26498 14.2949Z"
                    fill="#FBBC05"
                  />
                  <path
                    d="M12.0004 24.0001C15.2404 24.0001 17.9654 22.935 19.9454 21.095L16.0804 18.095C15.0054 18.82 13.6204 19.245 12.0004 19.245C8.8704 19.245 6.21537 17.135 5.2654 14.29L1.27539 17.385C3.25539 21.31 7.3104 24.0001 12.0004 24.0001Z"
                    fill="#34A853"
                  />
                </svg>
                Sign in with Google
              </a>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end

  def mount(_params, _session, socket) do
    email = Phoenix.Flash.get(socket.assigns.flash, :email)
    form = to_form(%{"email" => email, "remember_me" => "true"}, as: "user")
    {:ok, assign(socket, form: form), layout: false, temporary_assigns: [form: form]}
  end
end
