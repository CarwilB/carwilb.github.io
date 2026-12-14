<script>
// Client-side type filtering for the feed page: the All/Notes/Quotes/Posts
// tabs hide and show items without a page load. Tag chips link to static
// tag archive pages under /tags/.
(function () {
  // Quarto prefixes the listing div's id with "listing-" when it renders
  // the custom listing, so the plain id from feed.qmd doesn't exist.
  const root = document.getElementById("listing-feed-listing") ||
    document.getElementById("feed-listing");
  if (!root) return;
  const tabs = Array.from(root.querySelectorAll(".feed-tab[data-feed-tab]"));
  let typeFilter = "";

  const apply = function () {
    const container = root.querySelector(".feed-items");
    if (!container) return;
    let count = 0;
    let currentHeader = null;
    const headerHasItems = new Map();
    for (const el of Array.from(container.children)) {
      if (el.classList.contains("feed-month")) {
        currentHeader = el;
        headerHasItems.set(currentHeader, false);
        el.classList.remove("d-none");
      } else if (el.classList.contains("feed-item")) {
        const show = !typeFilter || el.dataset.feedType === typeFilter;
        el.classList.toggle("d-none", !show);
        if (show) {
          count++;
          if (currentHeader) headerHasItems.set(currentHeader, true);
        }
      }
    }
    headerHasItems.forEach(function (has, el) { el.classList.toggle("d-none", !has); });
    const empty = root.querySelector(".feed-empty");
    if (empty) empty.classList.toggle("d-none", count > 0);
    const params = new URLSearchParams();
    if (typeFilter) params.set("tab", typeFilter);
    const q = params.toString();
    history.replaceState(null, "", q ? "?" + q : location.pathname);
  };

  root.addEventListener("click", function (ev) {
    const tab = ev.target.closest(".feed-tab[data-feed-tab]");
    if (tab) {
      ev.preventDefault();
      typeFilter = tab.dataset.feedTab;
      tabs.forEach(function (t) { t.classList.toggle("active", t === tab); });
      apply();
    }
  });

  const params = new URLSearchParams(location.search);
  if (params.get("tab")) {
    typeFilter = params.get("tab");
    tabs.forEach(function (t) { t.classList.toggle("active", t.dataset.feedTab === typeFilter); });
    apply();
  }
})();
</script>
