import { afterEach, beforeEach, expect, it } from "vitest";
import { initSiteNavigation } from "../site_navigation.js";

let destroy;
let community;
let signup;
function navigate(path) {
  history.pushState(null, "", path);
  window.dispatchEvent(new CustomEvent("phx:navigate"));
}

beforeEach(() => {
  document.body.innerHTML = `
    <nav id="site-navigation">
      <a id="desktop-new-grid-nav-link" href="/my/learning?new=true">Create a grid</a>
      <a href="/community" data-site-page><span>Community</span></a>
      <a href="/features/ai-assistants" data-site-page aria-current="page">AI assistants</a>
      <a id="global-sign-up-link" href="/users/register" data-registration="/users/register"
         data-home-registration="/users/register?return_to=%2Fmy%2Flearning%3Fnew%3Dtrue">Join</a>
    </nav>`;
  community = document.querySelector("[href='/community']");
  signup = document.getElementById("global-sign-up-link");
  destroy = initSiteNavigation();
  window.addEventListener("click", preventNavigation);
});

function preventNavigation(event) { event.preventDefault(); }

afterEach(() => {
  destroy();
  window.removeEventListener("click", preventNavigation);
  history.replaceState(null, "", "/");
  document.body.innerHTML = "";
});

it("marks an ordinary click immediately and updates current page on navigation", () => {
  community.querySelector("span").click();
  expect(community.hasAttribute("data-nav-pending")).toBe(true);
  navigate("/community?category=all");
  expect(community.hasAttribute("data-nav-pending")).toBe(false);
  expect([...document.querySelectorAll('[aria-current="page"]')]).toEqual([community]);
  navigate("/g/a-grid");
  expect(document.querySelector('[aria-current="page"]')).toBeNull();
});

it("leaves new-tab clicks alone and clears stale state when restoring a page", () => {
  community.dispatchEvent(new MouseEvent("click", { bubbles: true, ctrlKey: true, cancelable: true }));
  expect(community.hasAttribute("data-nav-pending")).toBe(false);
  community.click();
  window.dispatchEvent(new Event("pageshow"));
  expect(community.hasAttribute("data-nav-pending")).toBe(false);
});

it("preserves the homepage creation destination only while on the homepage", () => {
  navigate("/");
  expect(new URL(signup.href).searchParams.get("return_to")).toBe("/my/learning?new=true");
  expect(signup.dataset.preserveAuthReturn).toBe("false");
  navigate("/community");
  expect(signup.getAttribute("href")).toBe("/users/register");
  expect(signup.dataset.preserveAuthReturn).toBeUndefined();
});

it("closes the account menu and moves focus to the destination after a live navigation", () => {
  document.getElementById("site-navigation").insertAdjacentHTML("beforeend", `
    <div id="account-menu">
      <a id="account-profile-link" data-site-page href="/u/Original">My Profile</a>
    </div>`);
  const menu = document.getElementById("account-menu");
  menu.hidePopover = () => { menu.hidden = true; };
  const profile = document.getElementById("account-profile-link");
  window.dispatchEvent(new CustomEvent("phx:profile-path", { detail: { path: "/u/Renamed" } }));
  expect(profile.pathname).toBe("/u/Renamed");
  profile.focus();
  profile.click();
  navigate(profile.pathname);
  document.body.insertAdjacentHTML("beforeend", '<main id="main-content" tabindex="-1"></main>');
  window.dispatchEvent(new CustomEvent("phx:page-loading-stop", { detail: { kind: "initial" } }));
  expect(menu.hidden).toBe(true);
  expect(profile.getAttribute("aria-current")).toBe("page");
  expect(document.activeElement).toBe(document.getElementById("main-content"));
});

it("uses the library destination, protects an open draft and resets on leaving", () => {
  const create = document.getElementById("desktop-new-grid-nav-link");
  const update = () => document.dispatchEvent(new Event("phx:update"));
  const content = document.createElement("main");
  document.body.appendChild(content);
  content.innerHTML = '<a id="learning-new-grid-tab" href="/my/learning?collection=8&new=true">Create</a>';
  update();
  expect(create.search).toBe("?collection=8&new=true");

  content.innerHTML = '<div id="learning-create-grid"><textarea id="new-idea-input">My draft</textarea></div>';
  update();
  create.click();
  expect(document.activeElement.id).toBe("new-idea-input");
  expect(document.activeElement.value).toBe("My draft");
  expect(create.hasAttribute("data-nav-pending")).toBe(false);

  content.remove();
  update();
  expect(create.getAttribute("href")).toBe("/my/learning?new=true");
});
