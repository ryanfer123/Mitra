// This page never signs a browser in. Remove the redirect payload before painting.
(() => {
  const fragment = new URLSearchParams(location.hash.slice(1));
  const query = new URLSearchParams(location.search);
  history.replaceState(null, "", location.pathname);
  const error = [fragment, query].some(p => p.has("error") || p.has("error_code") || p.has("error_description"));
  const signup = fragment.get("type") === "signup" && !!fragment.get("access_token");
  if (!error && !signup) return;
  document.addEventListener("DOMContentLoaded", () => {
    document.querySelector("h1").textContent = error ? "This link is no longer valid" : "Email confirmed";
    document.querySelector("p").textContent = error
      ? "Try signing in under Settings → Cloud in Mitra. If your email is still unconfirmed, request a new link and open only the latest email."
      : "On your Mac, open Mitra and sign in under Settings → Cloud.";
  });
})();
