(() => {
  const state = {
    options: [],
    scope: "all",
    group: "all",
    query: "",
  };

  const els = {
    list: document.getElementById("options-list"),
    search: document.getElementById("search"),
    clearSearch: document.getElementById("clear-search"),
    count: document.getElementById("result-count"),
    chips: document.getElementById("group-chips"),
    tabs: Array.from(document.querySelectorAll(".tab")),
    themeToggle: document.getElementById("theme-toggle"),
  };

  // --- Theme toggle ---
  const savedTheme = localStorage.getItem("undia-theme");
  if (savedTheme === "dark" || savedTheme === "light") {
    document.documentElement.setAttribute("data-theme", savedTheme);
  }
  els.themeToggle.addEventListener("click", () => {
    const isDark =
      document.documentElement.getAttribute("data-theme") === "dark" ||
      (!document.documentElement.hasAttribute("data-theme") &&
        window.matchMedia("(prefers-color-scheme: dark)").matches);
    const next = isDark ? "light" : "dark";
    document.documentElement.setAttribute("data-theme", next);
    localStorage.setItem("undia-theme", next);
  });

  // --- Copy buttons ---
  document.querySelectorAll(".copy-btn").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const target = document.getElementById(btn.dataset.copy);
      if (!target) return;
      try {
        await navigator.clipboard.writeText(target.textContent);
        const orig = btn.textContent;
        btn.textContent = "Copied!";
        setTimeout(() => (btn.textContent = orig), 1400);
      } catch {
        btn.textContent = "Copy failed";
      }
    });
  });

  // --- Helpers ---
  function escapeHtml(str) {
    return String(str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function extractText(val) {
    if (val === undefined || val === null) return "";
    if (typeof val === "string") return val;
    if (typeof val === "object" && typeof val.text === "string") return val.text;
    return JSON.stringify(val, null, 2);
  }

  // Minimal XSS-safe markdown formatting for option descriptions
  function renderDescription(raw) {
    const text = extractText(raw).trim();
    if (!text) return "";
    return text
      .split(/\n{2,}/)
      .map((para) => {
        let html = escapeHtml(para);
        html = html.replace(/`([^`]+)`/g, "<code>$1</code>");
        html = html.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
        html = html.replace(/\n/g, "<br />");
        return `<p>${html}</p>`;
      })
      .join("");
  }

  function cleanDeclaration(decl) {
    const raw = typeof decl === "string" ? decl : decl && (decl.name || decl.url || "");
    // Hide nix store hash prefix so paths look like core/modules/default.nix
    return raw.replace(/^\/nix\/store\/[^/]+\//, "");
  }

  function normalizeOptions(json, scope) {
    return Object.entries(json).map(([name, info]) => {
      const group = name.split(".")[0];
      const description = extractText(info.description);
      const defaultText = extractText(info.default);
      const exampleText = extractText(info.example);
      const typeText = extractText(info.type);
      const declarations = Array.isArray(info.declarations)
        ? info.declarations.map(cleanDeclaration).filter(Boolean)
        : [];
      const id = `${scope}-${name.replace(/[^a-zA-Z0-9_-]/g, "-")}`;
      const haystack = `${name} ${typeText} ${description} ${defaultText}`.toLowerCase();

      return {
        id,
        name,
        scope,
        group,
        type: typeText,
        description: info.description,
        defaultText,
        exampleText,
        readOnly: Boolean(info.readOnly),
        declarations,
        haystack,
      };
    });
  }

  function renderChips() {
    const scoped = state.options.filter(
      (o) => state.scope === "all" || o.scope === state.scope
    );
    const groups = Array.from(new Set(scoped.map((o) => o.group))).sort();
    if (state.group !== "all" && !groups.includes(state.group)) {
      state.group = "all";
    }

    const allBtn = `<button class="chip ${
      state.group === "all" ? "active" : ""
    }" type="button" data-group="all">all</button>`;

    const buttons = groups
      .map(
        (g) =>
          `<button class="chip ${
            state.group === g ? "active" : ""
          }" type="button" data-group="${escapeHtml(g)}">${escapeHtml(g)}</button>`
      )
      .join("");

    els.chips.innerHTML = allBtn + buttons;
    els.chips.querySelectorAll(".chip").forEach((chip) => {
      chip.addEventListener("click", () => {
        state.group = chip.dataset.group;
        renderChips();
        renderList();
      });
    });
  }

  function renderOptionCard(opt) {
    const descHtml = renderDescription(opt.description);
    const defaultRow = opt.defaultText
      ? `<dt>Default</dt><dd><pre><code>${escapeHtml(opt.defaultText)}</code></pre></dd>`
      : "";
    const exampleRow = opt.exampleText
      ? `<dt>Example</dt><dd><pre><code>${escapeHtml(opt.exampleText)}</code></pre></dd>`
      : "";
    const declRow = opt.declarations.length
      ? `<dt>Declared in</dt><dd>${opt.declarations
          .map((d) => `<code>${escapeHtml(d)}</code>`)
          .join(" ")}</dd>`
      : "";
    const roBadge = opt.readOnly
      ? `<span class="scope-pill">read-only</span>`
      : "";

    return `
      <article id="${escapeHtml(opt.id)}" class="option-card">
        <div class="option-head">
          <div class="option-name">${escapeHtml(opt.name)}</div>
          <div class="option-meta-badges">
            ${roBadge}
            <span class="scope-pill ${opt.scope === "reactive" ? "reactive" : ""}">
              ${escapeHtml(opt.scope)}
            </span>
            <a class="anchor-link" href="#${escapeHtml(opt.id)}" aria-label="Link to ${escapeHtml(opt.name)}">#</a>
          </div>
        </div>
        ${descHtml ? `<div class="option-desc">${descHtml}</div>` : ""}
        <dl class="option-fields">
          <dt>Type</dt>
          <dd><code>${escapeHtml(opt.type || "unknown")}</code></dd>
          ${defaultRow}
          ${exampleRow}
          ${declRow}
        </dl>
      </article>
    `;
  }

  function renderList() {
    const q = state.query.trim().toLowerCase();
    const filtered = state.options.filter((opt) => {
      if (state.scope !== "all" && opt.scope !== state.scope) return false;
      if (state.group !== "all" && opt.group !== state.group) return false;
      if (q && !opt.haystack.includes(q)) return false;
      return true;
    });

    els.count.textContent = `${filtered.length} / ${state.options.length} options`;
    els.clearSearch.hidden = q === "";

    if (filtered.length === 0) {
      els.list.innerHTML = `<div class="empty-state">No options match your filter.</div>`;
      return;
    }

    els.list.innerHTML = filtered.map(renderOptionCard).join("");
  }

  // --- Events ---
  els.search.addEventListener("input", (e) => {
    state.query = e.target.value;
    renderList();
  });

  els.clearSearch.addEventListener("click", () => {
    state.query = "";
    els.search.value = "";
    els.search.focus();
    renderList();
  });

  els.tabs.forEach((tab) => {
    tab.addEventListener("click", () => {
      state.scope = tab.dataset.scope;
      els.tabs.forEach((t) => {
        const active = t === tab;
        t.classList.toggle("active", active);
        t.setAttribute("aria-selected", String(active));
      });
      renderChips();
      renderList();
    });
  });

  document.addEventListener("keydown", (e) => {
    const inInput = ["INPUT", "TEXTAREA"].includes(document.activeElement.tagName);
    if (e.key === "/" && !inInput) {
      e.preventDefault();
      els.search.focus();
    } else if (e.key === "Escape" && document.activeElement === els.search) {
      state.query = "";
      els.search.value = "";
      els.search.blur();
      renderList();
    }
  });

  // --- Load JSON ---
  async function load() {
    try {
      const [appRes, reactiveRes] = await Promise.all([
        fetch("./data/app.json"),
        fetch("./data/reactive.json"),
      ]);
      if (!appRes.ok || !reactiveRes.ok) {
        throw new Error("Failed to fetch options JSON");
      }
      const [appJson, reactiveJson] = await Promise.all([
        appRes.json(),
        reactiveRes.json(),
      ]);

      state.options = [
        ...normalizeOptions(appJson, "app"),
        ...normalizeOptions(reactiveJson, "reactive"),
      ].sort((a, b) => a.name.localeCompare(b.name));

      renderChips();
      renderList();

      // Jump to deep-linked option after options finish rendering
      if (location.hash && location.hash.length > 1) {
        const target = document.getElementById(location.hash.slice(1));
        if (target) target.scrollIntoView();
      }
    } catch (err) {
      els.list.innerHTML = `<div class="empty-state">Could not load options documentation: ${escapeHtml(
        err.message
      )}</div>`;
    }
  }

  load();
})();