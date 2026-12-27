(function () {
  "use strict";

  const state = {
    mode: "markdown",
    theme: "light",
    lastPayload: null,
    mermaidCounter: 0,
    standaloneSVG: "",
    lightboxSVG: "",
    toastTimer: null,
    findQuery: "",
    findMatches: 0,
  };

  function postMessage(payload) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.vellum) {
        window.webkit.messageHandlers.vellum.postMessage(payload);
      }
    } catch (_) {
      // Ignore bridge errors when running outside WKWebView.
    }
  }

  function showToast(text) {
    const toast = document.getElementById("vellum-toast");
    if (!toast) return;
    toast.textContent = text;
    toast.hidden = false;
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(() => {
      toast.hidden = true;
    }, 1500);
  }

  function copyText(text, label) {
    if (!text) return;
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.vellum) {
      postMessage({ type: "copy", text });
      showToast(label || "Copied");
      return;
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(() => showToast(label || "Copied")).catch(() => {});
    }
  }

  function escapeHTML(str) {
    return String(str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function slugify(text, seen) {
    const base = String(text || "")
      .toLowerCase()
      .replace(/<[^>]+>/g, "")
      .replace(/[^a-z0-9\s-]/g, "")
      .trim()
      .replace(/\s+/g, "-") || "section";
    const count = seen.get(base) || 0;
    seen.set(base, count + 1);
    return count === 0 ? base : `${base}-${count}`;
  }

  function applyTheme(theme) {
    state.theme = theme === "dark" ? "dark" : "light";
    document.body.dataset.theme = state.theme;
    const link = document.getElementById("vellum-hljs-theme");
    if (link) {
      link.href =
        state.theme === "dark"
          ? "vellum://local/__app__/vendor/github-dark.min.css"
          : "vellum://local/__app__/vendor/github.min.css";
    }
    if (window.mermaid && typeof window.mermaid.initialize === "function") {
      window.mermaid.initialize({
        startOnLoad: false,
        theme: state.theme === "dark" ? "dark" : "neutral",
        securityLevel: "loose",
        fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif",
        flowchart: { useMaxWidth: true, htmlLabels: true },
        sequence: { useMaxWidth: true },
      });
    }
  }

  function createPanZoomController(stageEl, innerEl, zoomLabelEl) {
    let scale = 1;
    let tx = 0;
    let ty = 0;
    let dragging = false;
    let startX = 0;
    let startY = 0;
    let startTx = 0;
    let startTy = 0;

    function updateTransform() {
      innerEl.style.transform = `translate(${tx}px, ${ty}px) scale(${scale})`;
      if (zoomLabelEl) {
        zoomLabelEl.textContent = `${Math.round(scale * 100)}%`;
      }
    }

    function fit() {
      const svg = innerEl.querySelector("svg");
      if (!svg) return;
      const stageRect = stageEl.getBoundingClientRect();
      if (stageRect.width < 10 || stageRect.height < 10) return;

      const bbox = measureSVG(svg);
      const pad = 64;
      const availW = Math.max(120, stageRect.width - pad * 2);
      const availH = Math.max(120, stageRect.height - pad * 2);
      const fitScale = Math.min(availW / bbox.w, availH / bbox.h, 2.0);
      scale = Math.max(0.15, Number.isFinite(fitScale) ? fitScale : 1);

      const contentW = (bbox.w + 48) * scale;
      const contentH = (bbox.h + 48) * scale;
      tx = (stageRect.width - contentW) / 2;
      ty = (stageRect.height - contentH) / 2;
      updateTransform();
    }

    function zoomBy(factor, cx, cy) {
      const stageRect = stageEl.getBoundingClientRect();
      const pivotX = cx !== undefined ? cx - stageRect.left : stageRect.width / 2;
      const pivotY = cy !== undefined ? cy - stageRect.top : stageRect.height / 2;
      const nextScale = Math.min(8, Math.max(0.12, scale * factor));
      const ratio = nextScale / scale;
      tx = pivotX - (pivotX - tx) * ratio;
      ty = pivotY - (pivotY - ty) * ratio;
      scale = nextScale;
      updateTransform();
    }

    stageEl.addEventListener("pointerdown", (e) => {
      if (e.button !== 0 || e.target.closest("button") || e.target.closest(".vellum-stage-message")) return;
      dragging = true;
      startX = e.clientX;
      startY = e.clientY;
      startTx = tx;
      startTy = ty;
      stageEl.classList.add("is-dragging");
      stageEl.setPointerCapture(e.pointerId);
    });

    stageEl.addEventListener("pointermove", (e) => {
      if (!dragging) return;
      tx = startTx + (e.clientX - startX);
      ty = startTy + (e.clientY - startY);
      updateTransform();
    });

    function endDrag(e) {
      if (!dragging) return;
      dragging = false;
      stageEl.classList.remove("is-dragging");
      try {
        stageEl.releasePointerCapture(e.pointerId);
      } catch (_) {}
    }

    stageEl.addEventListener("pointerup", endDrag);
    stageEl.addEventListener("pointercancel", endDrag);

    stageEl.addEventListener(
      "wheel",
      (e) => {
        if (e.target.closest(".vellum-stage-message")) return;
        e.preventDefault();
        const factor = e.deltaY < 0 ? 1.12 : 1 / 1.12;
        if (e.ctrlKey || e.metaKey) {
          zoomBy(Math.exp(-e.deltaY * 0.01), e.clientX, e.clientY);
        } else {
          tx -= e.deltaX;
          ty -= e.deltaY;
          if (Math.abs(e.deltaX) < 0.01 && Math.abs(e.deltaY) > 0) {
            zoomBy(factor, e.clientX, e.clientY);
          } else {
            updateTransform();
          }
        }
      },
      { passive: false }
    );

    stageEl.addEventListener("dblclick", (e) => {
      if (e.target.closest("button")) return;
      fit();
    });

    return { fit, zoomBy };
  }

  function measureSVG(svg) {
    const viewBox = svg.getAttribute("viewBox");
    if (viewBox) {
      const parts = viewBox.trim().split(/[\s,]+/).map(Number);
      if (parts.length === 4 && parts[2] > 0 && parts[3] > 0) {
        svg.setAttribute("width", String(parts[2]));
        svg.setAttribute("height", String(parts[3]));
        return { w: parts[2], h: parts[3] };
      }
    }
    const rect = svg.getBoundingClientRect();
    const w = parseFloat(svg.getAttribute("width")) || rect.width || 400;
    const h = parseFloat(svg.getAttribute("height")) || rect.height || 300;
    return { w, h };
  }

  const stageController = createPanZoomController(
    document.getElementById("vellum-stage"),
    document.getElementById("vellum-stage-inner"),
    document.getElementById("vellum-stage-zoom")
  );

  const lightboxController = createPanZoomController(
    document.getElementById("vellum-lightbox-stage"),
    document.getElementById("vellum-lightbox-inner"),
    document.getElementById("vellum-lightbox-zoom")
  );

  document.getElementById("vellum-stage-hud").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-stage-action]");
    if (!btn) return;
    const action = btn.dataset.stageAction;
    if (action === "zoom-in") stageController.zoomBy(1.22);
    if (action === "zoom-out") stageController.zoomBy(1 / 1.22);
    if (action === "fit") stageController.fit();
    if (action === "copy") copyText(state.standaloneSVG, "Copied SVG");
  });

  document.getElementById("vellum-lightbox").addEventListener("click", (e) => {
    if (e.target.closest("[data-lightbox-close]")) {
      closeLightbox();
      return;
    }
    const btn = e.target.closest("button[data-lightbox-action]");
    if (!btn) return;
    const action = btn.dataset.lightboxAction;
    if (action === "zoom-in") lightboxController.zoomBy(1.22);
    if (action === "zoom-out") lightboxController.zoomBy(1 / 1.22);
    if (action === "fit") lightboxController.fit();
    if (action === "copy") copyText(state.lightboxSVG, "Copied SVG");
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") {
      closeLightbox();
    }
  });

  function openLightbox(title, svgMarkup) {
    const lb = document.getElementById("vellum-lightbox");
    const inner = document.getElementById("vellum-lightbox-inner");
    const titleEl = document.getElementById("vellum-lightbox-title");
    state.lightboxSVG = svgMarkup;
    titleEl.textContent = title || "Diagram";
    inner.innerHTML = svgMarkup;
    lb.hidden = false;
    requestAnimationFrame(() => lightboxController.fit());
  }

  function closeLightbox() {
    const lb = document.getElementById("vellum-lightbox");
    const inner = document.getElementById("vellum-lightbox-inner");
    state.lightboxSVG = "";
    if (inner) inner.innerHTML = "";
    if (lb) lb.hidden = true;
  }

  function errorCardHTML(title, message, rawSource) {
    const details = rawSource
      ? `<details><summary>Show source</summary><pre>${escapeHTML(rawSource)}</pre></details>`
      : "";
    return (
      `<div class="vellum-diagram-error">` +
      `<div class="vellum-diagram-error-title">${escapeHTML(title)}</div>` +
      `<pre class="vellum-diagram-error-msg">${escapeHTML(message)}</pre>` +
      details +
      `</div>`
    );
  }

  function buildDiagramCard(kindLabel, svgMarkup) {
    const card = document.createElement("div");
    card.className = "vellum-diagram-card";
    card.dataset.diagramKind = kindLabel.toLowerCase();

    const toolbar = document.createElement("div");
    toolbar.className = "vellum-diagram-toolbar";
    toolbar.innerHTML =
      `<button type="button" data-action="zoom-out" title="Zoom Out">−</button>` +
      `<button type="button" data-action="reset" title="Reset Zoom">100%</button>` +
      `<button type="button" data-action="zoom-in" title="Zoom In">+</button>` +
      `<button type="button" data-action="expand" title="Expand">Expand</button>` +
      `<button type="button" data-action="copy" title="Copy SVG">Copy</button>`;

    const viewport = document.createElement("div");
    viewport.className = "vellum-diagram-viewport";

    const content = document.createElement("div");
    content.className = "vellum-diagram-content";
    content.innerHTML = svgMarkup;
    viewport.appendChild(content);

    const badge = document.createElement("div");
    badge.className = "vellum-diagram-badge";
    badge.textContent = kindLabel;

    card.appendChild(toolbar);
    card.appendChild(viewport);
    card.appendChild(badge);

    let zoom = 1;
    toolbar.addEventListener("click", (e) => {
      const btn = e.target.closest("button[data-action]");
      if (!btn) return;
      const action = btn.dataset.action;
      if (action === "zoom-in") {
        zoom = Math.min(3.5, zoom * 1.2);
        content.style.transform = `scale(${zoom})`;
      } else if (action === "zoom-out") {
        zoom = Math.max(0.4, zoom / 1.2);
        content.style.transform = `scale(${zoom})`;
      } else if (action === "reset") {
        zoom = 1;
        content.style.transform = "scale(1)";
      } else if (action === "expand") {
        openLightbox(`${kindLabel} Diagram`, svgMarkup);
      } else if (action === "copy") {
        copyText(svgMarkup, "Copied SVG");
      }
    });

    return card;
  }

  function renderFrontmatter(entries) {
    const container = document.getElementById("vellum-frontmatter");
    if (!entries || !entries.length) {
      container.hidden = true;
      container.innerHTML = "";
      return;
    }
    const pills = entries
      .map(
        (entry) =>
          `<span class="vellum-fm-pill"><span class="vellum-fm-key">${escapeHTML(entry.key)}</span>` +
          `<span>${escapeHTML(entry.value)}</span></span>`
      )
      .join("");
    container.innerHTML = `<div class="vellum-frontmatter-pills">${pills}</div>`;
    container.hidden = false;
  }

  function transformCallouts(article) {
    const map = {
      NOTE: "note",
      TIP: "tip",
      IMPORTANT: "important",
      WARNING: "warning",
      CAUTION: "caution",
    };
    const quotes = article.querySelectorAll("blockquote");
    quotes.forEach((bq) => {
      const firstP = bq.querySelector("p");
      if (!firstP) return;
      const match = firstP.innerHTML.match(/^\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*(?:<br\s*\/?>|\n)?/i);
      if (!match) return;
      const key = match[1].toUpperCase();
      firstP.innerHTML = firstP.innerHTML.slice(match[0].length);
      if (!firstP.textContent.trim() && !firstP.querySelector("*")) {
        firstP.remove();
      }
      const wrapper = document.createElement("div");
      wrapper.className = `vellum-callout vellum-callout-${map[key]}`;
      const title = document.createElement("div");
      title.className = "vellum-callout-title";
      title.textContent = key;
      wrapper.appendChild(title);
      while (bq.firstChild) {
        wrapper.appendChild(bq.firstChild);
      }
      bq.replaceWith(wrapper);
    });
  }

  function wrapTables(article) {
    article.querySelectorAll("table").forEach((table) => {
      if (table.parentElement && table.parentElement.classList.contains("vellum-table-wrap")) return;
      const wrap = document.createElement("div");
      wrap.className = "vellum-table-wrap";
      table.replaceWith(wrap);
      wrap.appendChild(table);
    });
  }

  function attachCodeButtons(article) {
    article.querySelectorAll(".vellum-code-block").forEach((block) => {
      const btn = block.querySelector("button[data-copy-code]");
      const codeEl = block.querySelector("code");
      if (!btn || !codeEl) return;
      btn.addEventListener("click", () => {
        copyText(codeEl.textContent || "", "Copied code");
      });
    });
  }

  async function renderEmbeddedMermaid(article) {
    const hosts = Array.from(article.querySelectorAll(".vellum-mermaid-host"));
    if (!hosts.length || !window.mermaid) return;

    for (const host of hosts) {
      const source = host.getAttribute("data-source") || "";
      const id = `vellum-mmd-${++state.mermaidCounter}`;
      try {
        const result = await window.mermaid.render(id, source);
        const card = buildDiagramCard("Mermaid", result.svg);
        host.replaceWith(card);
      } catch (err) {
        const message = err && err.message ? err.message : String(err);
        host.outerHTML = errorCardHTML("Mermaid syntax error", message, source);
      }
    }
  }

  async function renderStandaloneMermaid(source) {
    const stageInner = document.getElementById("vellum-stage-inner");
    const existingMsg = document.querySelector(".vellum-stage-message");
    if (existingMsg) existingMsg.remove();
    stageInner.innerHTML = "";
    state.standaloneSVG = "";

    if (!window.mermaid) {
      showStageMessage(errorCardHTML("Mermaid unavailable", "Bundled Mermaid script failed to load.", source));
      return;
    }

    const id = `vellum-standalone-mmd-${++state.mermaidCounter}`;
    try {
      const result = await window.mermaid.render(id, source);
      state.standaloneSVG = result.svg;
      stageInner.innerHTML = result.svg;
      requestAnimationFrame(() => stageController.fit());
    } catch (err) {
      const message = err && err.message ? err.message : String(err);
      showStageMessage(errorCardHTML("Mermaid syntax error", message, source));
    }
  }

  function showStageMessage(html) {
    const stage = document.getElementById("vellum-stage");
    const old = stage.querySelector(".vellum-stage-message");
    if (old) old.remove();
    const div = document.createElement("div");
    div.className = "vellum-stage-message";
    div.innerHTML = html;
    stage.appendChild(div);
  }

  function setModeVisibility(mode) {
    state.mode = mode;
    document.body.dataset.mode = mode;
    const article = document.getElementById("vellum-article");
    const fm = document.getElementById("vellum-frontmatter");
    const stage = document.getElementById("vellum-stage");
    const isDiagram = mode === "mermaid" || mode === "uml";
    article.hidden = isDiagram;
    if (isDiagram) fm.hidden = true;
    stage.hidden = !isDiagram;
  }

  async function renderMarkdown(markdown, frontmatter, preserveScroll) {
    const scrollY = preserveScroll ? window.scrollY : 0;
    const article = document.getElementById("vellum-article");
    renderFrontmatter(frontmatter);

    const seenSlugs = new Map();
    const tocItems = [];

    const renderer = {
      heading(token) {
        const depth = token.depth || 1;
        const innerHTML = this.parser.parseInline(token.tokens || []);
        const plainText = String(token.text || "").replace(/<[^>]+>/g, "").trim();
        const id = slugify(plainText, seenSlugs);
        tocItems.push({ id, level: depth, title: plainText });
        return (
          `<h${depth} id="${escapeHTML(id)}">` +
          `<a class="vellum-heading-anchor" href="#${escapeHTML(id)}" aria-hidden="true">#</a>` +
          `${innerHTML}</h${depth}>\n`
        );
      },
      code(token) {
        const rawCode = token.text || "";
        const rawLang = (token.lang || "").trim().split(/\s+/)[0].toLowerCase();
        if (rawLang === "mermaid") {
          return (
            `<div class="vellum-mermaid-host" data-source="${escapeHTML(rawCode)}">` +
            `<div class="vellum-diagram-loading">Rendering Mermaid…</div>` +
            `</div>\n`
          );
        }

        let highlighted = escapeHTML(rawCode);
        if (window.hljs) {
          try {
            if (rawLang && window.hljs.getLanguage(rawLang)) {
              highlighted = window.hljs.highlight(rawCode, { language: rawLang }).value;
            } else {
              highlighted = window.hljs.highlightAuto(rawCode).value;
            }
          } catch (_) {
            highlighted = escapeHTML(rawCode);
          }
        }

        const langBadge = rawLang
          ? `<span class="vellum-code-lang">${escapeHTML(rawLang)}</span>`
          : "";
        return (
          `<div class="vellum-code-block">` +
          `<div class="vellum-code-toolbar">${langBadge}` +
          `<button type="button" class="vellum-micro-btn" data-copy-code>Copy</button></div>` +
          `<pre><code class="hljs${rawLang ? ` language-${escapeHTML(rawLang)}` : ""}">${highlighted}</code></pre>` +
          `</div>\n`
        );
      },
    };

    const markedAPI = window.marked;
    const parser = typeof markedAPI.Marked === "function"
      ? new markedAPI.Marked({ gfm: true, breaks: false, renderer })
      : markedAPI;
    if (parser === markedAPI) {
      markedAPI.setOptions({ gfm: true, breaks: false });
      markedAPI.use({ renderer });
    }
    article.innerHTML = parser.parse(markdown || "");

    transformCallouts(article);
    wrapTables(article);
    attachCodeButtons(article);
    postMessage({ type: "toc", items: tocItems });

    await renderEmbeddedMermaid(article);
    if (preserveScroll) {
      window.scrollTo({ top: scrollY, behavior: "instant" });
    }
    postMessage({ type: "rendered", mode: "markdown" });
  }

  window.VellumReader = {
    async renderPayload(payload) {
      closeLightbox();
      state.lastPayload = payload;
      applyTheme(payload.theme || "light");
      setModeVisibility(payload.mode || "markdown");

      if (payload.mode === "markdown") {
        await renderMarkdown(payload.markdown || "", payload.frontmatter || [], Boolean(payload.preserveScroll));
      } else if (payload.mode === "mermaid") {
        await renderStandaloneMermaid(payload.diagramSource || "");
        postMessage({ type: "rendered", mode: "mermaid" });
      } else if (payload.mode === "uml") {
        const inner = document.getElementById("vellum-stage-inner");
        inner.innerHTML = "";
        state.standaloneSVG = "";
        showStageMessage(`<div class="vellum-diagram-loading">Rendering UML diagram…</div>`);
      }
    },

    setEmbeddedUML(id, result) {
      const host = document.querySelector(`.vellum-uml-host[data-uml-id="${CSS.escape(id)}"]`);
      if (!host) return;
      if (result && result.svg) {
        const card = buildDiagramCard("UML", result.svg);
        host.replaceWith(card);
      } else {
        const msg = (result && result.errorMessage) || "Failed to render UML diagram.";
        const src = (result && result.source) || "";
        host.outerHTML = errorCardHTML("UML render error", msg, src);
      }
    },

    setStandaloneUML(result) {
      const stage = document.getElementById("vellum-stage");
      const inner = document.getElementById("vellum-stage-inner");
      const old = stage.querySelector(".vellum-stage-message");
      if (old) old.remove();

      if (result && result.svg) {
        state.standaloneSVG = result.svg;
        inner.innerHTML = result.svg;
        requestAnimationFrame(() => stageController.fit());
      } else {
        state.standaloneSVG = "";
        inner.innerHTML = "";
        const msg = (result && result.errorMessage) || "Failed to render UML diagram.";
        const src = (result && result.source) || "";
        showStageMessage(errorCardHTML("UML render error", msg, src));
      }
      postMessage({ type: "rendered", mode: "uml" });
    },

    async setTheme(theme) {
      applyTheme(theme);
      if (state.lastPayload && state.mode === "markdown") {
        state.lastPayload.theme = state.theme;
        // Re-render mermaid diagrams in-place by re-running the markdown body.
        const preserveScroll = true;
        await renderMarkdown(state.lastPayload.markdown || "", state.lastPayload.frontmatter || [], preserveScroll);
      } else if (state.lastPayload && state.mode === "mermaid") {
        state.lastPayload.theme = state.theme;
        await renderStandaloneMermaid(state.lastPayload.diagramSource || "");
      }
    },

    scrollToHeading(id) {
      const el = document.getElementById(id);
      if (el) {
        el.scrollIntoView({ behavior: "smooth", block: "start" });
      }
    },

    find(query, backwards) {
      if (!query) {
        window.getSelection()?.removeAllRanges();
        return { found: false };
      }
      const found = window.find(query, false, Boolean(backwards), true, false, false, false);
      return { found };
    },

    clearFind() {
      window.getSelection()?.removeAllRanges();
    },

    fitStage() {
      stageController.fit();
    },
  };
})();
