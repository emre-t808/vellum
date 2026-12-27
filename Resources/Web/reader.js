(function () {
  "use strict";

  const STAGE_BGS = ["grid", "light", "dark", "checker"];
  const STAGE_BG_LABELS = { grid: "Grid", light: "Light", dark: "Dark", checker: "Checker" };
  const DIAGRAM_MODES = new Set(["mermaid", "uml", "svg", "graphviz", "d2", "vegalite"]);

  const state = {
    mode: "markdown",
    theme: "light",
    typography: "sans",
    hideCodeBlocks: false,
    lastPayload: null,
    mermaidCounter: 0,
    vegaCounter: 0,
    pendingDiagramSources: new Map(),
    embeddedDiagrams: {
      uml: new Map(),
      dot: new Map(),
      d2: new Map(),
    },
    standaloneSVG: "",
    standaloneTitle: "diagram",
    lightboxSVG: "",
    lightboxTitle: "diagram",
    stageBgIndex: 0,
    toastTimer: null,
    findQuery: "",
    findHits: [],
    findActiveIndex: -1,
    presentationActive: false,
    slides: [],
    slideIndex: 0,
    studyMode: false,
    ankiCards: [],
    ttsBlocks: [],
    jsonlRawMode: false,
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
    }, 1700);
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
    const base =
      String(text || "")
        .toLowerCase()
        .replace(/<[^>]+>/g, "")
        .replace(/[^a-z0-9\s-]/g, "")
        .trim()
        .replace(/\s+/g, "-") || "section";
    const count = seen.get(base) || 0;
    seen.set(base, count + 1);
    return count === 0 ? base : `${base}-${count}`;
  }

  function sanitizeHTML(html) {
    if (!window.DOMPurify) return html;
    return window.DOMPurify.sanitize(html, {
      ADD_TAGS: ["input", "details", "summary"],
      ADD_ATTR: [
        "class",
        "id",
        "data-uml-id",
        "data-dot-id",
        "data-d2-id",
        "data-source",
        "data-source-id",
        "data-spec",
        "data-latex",
        "data-task-index",
        "data-tts-index",
        "data-cloze-id",
        "data-cloze-answer",
        "data-cloze-hint",
        "type",
        "checked",
        "disabled",
        "target",
        "aria-hidden",
        "open",
      ],
      ALLOW_UNKNOWN_PROTOCOLS: false,
      FORBID_TAGS: ["script", "iframe", "object", "embed", "form", "style"],
      FORBID_ATTR: ["onerror", "onload", "onclick", "onmouseover", "onfocus"],
    });
  }

  function sanitizeSVG(svgMarkup) {
    if (!window.DOMPurify) return svgMarkup;
    return window.DOMPurify.sanitize(svgMarkup, {
      USE_PROFILES: { svg: true, svgFilters: true },
      FORBID_TAGS: ["script", "foreignObject"],
      FORBID_ATTR: ["onerror", "onload", "onclick", "onmouseover"],
    });
  }

  function isDarkLike() {
    return state.theme === "dark";
  }

  function applyPreferences(theme, typography, hideCodeBlocks) {
    if (theme === "dark" || theme === "paper" || theme === "light") {
      state.theme = theme;
    }
    if (typography) {
      state.typography = typography;
    }
    if (typeof hideCodeBlocks === "boolean") {
      state.hideCodeBlocks = hideCodeBlocks;
    }

    document.body.dataset.theme = state.theme;
    document.body.dataset.typography = state.typography;
    document.body.dataset.hideCode = state.hideCodeBlocks ? "true" : "false";

    const link = document.getElementById("vellum-hljs-theme");
    if (link) {
      link.href = isDarkLike()
        ? "vellum://local/__app__/vendor/github-dark.min.css"
        : "vellum://local/__app__/vendor/github.min.css";
    }

    if (window.mermaid && typeof window.mermaid.initialize === "function") {
      window.mermaid.initialize({
        startOnLoad: false,
        theme: isDarkLike() ? "dark" : state.theme === "paper" ? "base" : "neutral",
        securityLevel: "strict",
        fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif",
        flowchart: { useMaxWidth: true, htmlLabels: true },
        sequence: { useMaxWidth: true },
      });
    }
  }

  function updateReadingProgress() {
    const bar = document.getElementById("vellum-progress-bar");
    const fill = document.getElementById("vellum-progress-fill");
    if (!bar || !fill) return;
    if (DIAGRAM_MODES.has(state.mode) || state.presentationActive) {
      bar.hidden = true;
      return;
    }
    const maxScroll = document.documentElement.scrollHeight - window.innerHeight;
    if (maxScroll <= 120) {
      bar.hidden = true;
      return;
    }
    bar.hidden = false;
    const pct = Math.min(100, Math.max(0, (window.scrollY / maxScroll) * 100));
    fill.style.width = `${pct.toFixed(1)}%`;
  }

  window.addEventListener("scroll", updateReadingProgress, { passive: true });
  window.addEventListener("resize", updateReadingProgress, { passive: true });

  /* ---------- SVG -> 2x PNG rasterizer ---------- */

  function measureSVGMarkup(svgMarkup) {
    const parser = new DOMParser();
    const doc = parser.parseFromString(svgMarkup, "image/svg+xml");
    const svg = doc.querySelector("svg");
    if (!svg) return { w: 800, h: 600, svg: svgMarkup };

    let w = parseFloat(svg.getAttribute("width")) || 0;
    let h = parseFloat(svg.getAttribute("height")) || 0;
    const vb = svg.getAttribute("viewBox");
    if (vb) {
      const parts = vb.trim().split(/[\s,]+/).map(Number);
      if (parts.length === 4 && parts[2] > 0 && parts[3] > 0) {
        if (!w || String(svg.getAttribute("width") || "").includes("%")) w = parts[2];
        if (!h || String(svg.getAttribute("height") || "").includes("%")) h = parts[3];
      }
    }
    if (w < 10) w = 800;
    if (h < 10) h = 500;
    if (!svg.getAttribute("xmlns")) {
      svg.setAttribute("xmlns", "http://www.w3.org/2000/svg");
    }
    svg.setAttribute("width", String(w));
    svg.setAttribute("height", String(h));
    return { w, h, svg: new XMLSerializer().serializeToString(svg) };
  }

  async function svgToPngDataURL(svgMarkup, scale = 2, bgColor = null) {
    const measured = measureSVGMarkup(svgMarkup);
    const pad = 20;
    const width = Math.ceil((measured.w + pad * 2) * scale);
    const height = Math.ceil((measured.h + pad * 2) * scale);
    const canvas = document.createElement("canvas");
    canvas.width = Math.min(width, 4096);
    canvas.height = Math.min(height, 4096);
    const ctx = canvas.getContext("2d");
    const effectiveScaleX = canvas.width / (measured.w + pad * 2);
    const effectiveScaleY = canvas.height / (measured.h + pad * 2);
    const s = Math.min(effectiveScaleX, effectiveScaleY);

    const fill = bgColor || (isDarkLike() ? "#1c1c1f" : state.theme === "paper" ? "#fbf8f1" : "#ffffff");
    ctx.fillStyle = fill;
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    const blob = new Blob([measured.svg], { type: "image/svg+xml;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    try {
      const img = await new Promise((resolve, reject) => {
        const timer = setTimeout(() => reject(new Error("SVG rasterize timeout")), 3000);
        const el = new Image();
        el.onload = () => { clearTimeout(timer); resolve(el); };
        el.onerror = (err) => { clearTimeout(timer); reject(err); };
        el.src = url;
      });
      const drawW = measured.w * s;
      const drawH = measured.h * s;
      const dx = (canvas.width - drawW) / 2;
      const dy = (canvas.height - drawH) / 2;
      ctx.drawImage(img, dx, dy, drawW, drawH);
      return canvas.toDataURL("image/png");
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  async function copyDiagramAsPNG(svgMarkup) {
    if (!svgMarkup) return;
    try {
      const dataURL = await svgToPngDataURL(svgMarkup, 2);
      postMessage({ type: "copyPNG", dataURL });
      showToast("Copied 2× PNG");
    } catch (_) {
      showToast("PNG export failed");
    }
  }

  async function saveDiagram(svgMarkup, name) {
    if (!svgMarkup) return;
    let pngDataURL = "";
    try {
      pngDataURL = await svgToPngDataURL(svgMarkup, 2);
    } catch (_) {}
    postMessage({ type: "saveDiagram", svg: svgMarkup, pngDataURL, defaultName: name || "diagram" });
  }

  /* ---------- Pan / zoom stage ---------- */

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
    if (action === "cycle-bg") {
      state.stageBgIndex = (state.stageBgIndex + 1) % STAGE_BGS.length;
      const bg = STAGE_BGS[state.stageBgIndex];
      document.body.dataset.stageBg = bg;
      btn.textContent = STAGE_BG_LABELS[bg];
    }
    if (action === "copy") copyText(state.standaloneSVG, "Copied SVG");
    if (action === "copy-png") copyDiagramAsPNG(state.standaloneSVG);
    if (action === "save") saveDiagram(state.standaloneSVG, state.standaloneTitle);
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
    if (action === "copy-png") copyDiagramAsPNG(state.lightboxSVG);
    if (action === "save") saveDiagram(state.lightboxSVG, state.lightboxTitle);
  });

  document.getElementById("vellum-slides").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-slide-action]");
    if (!btn) return;
    const action = btn.dataset.slideAction;
    if (action === "prev") goToSlide(state.slideIndex - 1);
    if (action === "next") goToSlide(state.slideIndex + 1);
    if (action === "exit") {
      setPresentationMode(false);
      postMessage({ type: "presentationClosed" });
    }
  });

  document.getElementById("vellum-study-bar").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-study-action]");
    if (!btn) return;
    const action = btn.dataset.studyAction;
    if (action === "reveal-all") {
      document.querySelectorAll(".vellum-cloze").forEach((el) => el.classList.add("is-revealed"));
      document.querySelectorAll(".vellum-study-mask").forEach((el) => el.classList.add("is-revealed"));
      updateStudyStats();
    } else if (action === "hide-all") {
      document.querySelectorAll(".vellum-cloze").forEach((el) => el.classList.remove("is-revealed"));
      document.querySelectorAll(".vellum-study-mask").forEach((el) => el.classList.remove("is-revealed"));
      updateStudyStats();
    } else if (action === "export-anki") {
      postMessage({ type: "exportAnkiTSV", tsv: buildAnkiTSV() });
    } else if (action === "exit") {
      setStudyMode(false);
      postMessage({ type: "studyClosed" });
    }
  });

  document.addEventListener("keydown", (e) => {
    if (state.presentationActive) {
      if (e.key === "ArrowRight" || e.key === " " || e.key === "PageDown") {
        e.preventDefault();
        goToSlide(state.slideIndex + 1);
      } else if (e.key === "ArrowLeft" || e.key === "PageUp") {
        e.preventDefault();
        goToSlide(state.slideIndex - 1);
      } else if (e.key === "Escape") {
        e.preventDefault();
        setPresentationMode(false);
        postMessage({ type: "presentationClosed" });
      }
      return;
    }
    if (e.key === "Escape") {
      closeLightbox();
    }
  });

  function openLightbox(title, svgMarkup) {
    const lb = document.getElementById("vellum-lightbox");
    const inner = document.getElementById("vellum-lightbox-inner");
    const titleEl = document.getElementById("vellum-lightbox-title");
    state.lightboxSVG = svgMarkup;
    state.lightboxTitle = title || "diagram";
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
      `<button type="button" data-action="copy" title="Copy SVG">SVG</button>` +
      `<button type="button" data-action="copy-png" title="Copy 2x PNG">PNG</button>` +
      `<button type="button" data-action="save" title="Save Diagram">Save</button>`;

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
      } else if (action === "copy-png") {
        copyDiagramAsPNG(svgMarkup);
      } else if (action === "save") {
        saveDiagram(svgMarkup, `${kindLabel.toLowerCase()}-diagram`);
      }
    });

    return card;
  }

  /* ---------- Frontmatter, Callouts, Tables, Code, Checkboxes ---------- */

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

  function wireInteractiveCheckboxes(article) {
    const checkboxes = article.querySelectorAll('li > input[type="checkbox"]');
    checkboxes.forEach((cb, index) => {
      cb.disabled = false;
      cb.dataset.taskIndex = String(index);
      cb.addEventListener("change", () => {
        const li = cb.closest("li");
        if (li) li.classList.toggle("vellum-task-done", cb.checked);
        postMessage({ type: "toggleTask", index });
      });
      if (cb.checked) {
        const li = cb.closest("li");
        if (li) li.classList.add("vellum-task-done");
      }
    });
  }

  /* ---------- Math extraction & KaTeX ---------- */

  function extractMath(markdown) {
    const codeTokens = [];
    const mathTokens = [];

    // Protect fenced code blocks first.
    let protectedText = String(markdown || "").replace(/(`{3,}|~{3,})[\s\S]*?\1/g, (match) => {
      const idx = codeTokens.push(match) - 1;
      return `VELLUMCODEBLOCK_${idx}_END`;
    });

    // Protect inline code spans.
    protectedText = protectedText.replace(/`[^`\n]+`/g, (match) => {
      const idx = codeTokens.push(match) - 1;
      return `VELLUMCODEBLOCK_${idx}_END`;
    });

    // Display math: $$...$$
    protectedText = protectedText.replace(/\$\$([\s\S]+?)\$\$/g, (_, expr) => {
      const idx = mathTokens.push({ expr: expr.trim(), display: true }) - 1;
      return `\n\nVELLUMMATH_${idx}_END\n\n`;
    });

    // Display math: \[...\]
    protectedText = protectedText.replace(/\\\[([\s\S]+?)\\\]/g, (_, expr) => {
      const idx = mathTokens.push({ expr: expr.trim(), display: true }) - 1;
      return `\n\nVELLUMMATH_${idx}_END\n\n`;
    });

    // Inline math: \(...\)
    protectedText = protectedText.replace(/\\\((.+?)\\\)/g, (_, expr) => {
      const idx = mathTokens.push({ expr: expr.trim(), display: false }) - 1;
      return `VELLUMMATH_${idx}_END`;
    });

    // Inline math: $...$ (avoid matching prices like $100 or spaces right inside $)
    protectedText = protectedText.replace(/(?<![\\$\w])\$([^\s$](?:[^$\n]*?[^\s$])?)\$(?!\w)/g, (_, expr) => {
      const idx = mathTokens.push({ expr: expr.trim(), display: false }) - 1;
      return `VELLUMMATH_${idx}_END`;
    });

    // Restore code blocks so marked renders them normally.
    protectedText = protectedText.replace(/VELLUMCODEBLOCK_(\d+)_END/g, (_, i) => codeTokens[Number(i)]);
    return { text: protectedText, mathTokens };
  }

  function renderMathPlaceholders(container, mathTokens) {
    if (!mathTokens.length) return;
    let html = container.innerHTML;
    html = html.replace(/(?:<p>)?VELLUMMATH_(\d+)_END(?:<\/p>)?/g, (full, idxStr) => {
      const token = mathTokens[Number(idxStr)];
      if (!token) return full;
      const escapedLatex = escapeHTML(token.expr);
      if (window.katex && typeof window.katex.renderToString === "function") {
        try {
          const rendered = window.katex.renderToString(token.expr, {
            displayMode: token.display,
            throwOnError: false,
            strict: false,
          });
          if (token.display) {
            return `<div class="vellum-math-block" data-latex="${escapedLatex}" title="Click to copy LaTeX">${rendered}</div>`;
          }
          return `<span class="vellum-math" data-latex="${escapedLatex}" title="Click to copy LaTeX">${rendered}</span>`;
        } catch (_) {}
      }
      return token.display
        ? `<pre class="vellum-math-block" data-latex="${escapedLatex}">${escapedLatex}</pre>`
        : `<code class="vellum-math" data-latex="${escapedLatex}">${escapedLatex}</code>`;
    });
    container.innerHTML = html;

    container.querySelectorAll(".vellum-math-block, .vellum-math").forEach((el) => {
      el.addEventListener("click", () => {
        const latex = el.getAttribute("data-latex");
        if (latex) copyText(latex, "Copied LaTeX");
      });
    });
  }

  /* ---------- Embedded Mermaid & Vega-Lite ---------- */

  async function renderEmbeddedMermaid(article) {
    const hosts = Array.from(article.querySelectorAll(".vellum-mermaid-host"));
    if (!hosts.length || !window.mermaid) return;

    for (const host of hosts) {
      const sourceID = host.getAttribute("data-source-id") || "";
      const source = state.pendingDiagramSources.get(sourceID) || host.getAttribute("data-source") || "";
      state.pendingDiagramSources.delete(sourceID);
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

  async function renderVegaSpecToSVG(source) {
    if (!window.vegaEmbed) {
      throw new Error("Vega-Embed bundle is unavailable.");
    }
    const spec = JSON.parse(source);
    const sandbox = document.createElement("div");
    sandbox.style.position = "fixed";
    sandbox.style.left = "-9999px";
    sandbox.style.top = "-9999px";
    document.body.appendChild(sandbox);
    try {
      const result = await window.vegaEmbed(sandbox, spec, {
        renderer: "svg",
        actions: false,
        theme: isDarkLike() ? "dark" : undefined,
        config: {
          background: "transparent",
        },
      });
      const svg = await result.view.toSVG();
      result.finalize();
      return svg;
    } finally {
      sandbox.remove();
    }
  }

  async function renderEmbeddedVega(article) {
    const hosts = Array.from(article.querySelectorAll(".vellum-vega-host"));
    if (!hosts.length) return;
    for (const host of hosts) {
      const sourceID = host.getAttribute("data-source-id") || "";
      const source = state.pendingDiagramSources.get(sourceID) || host.getAttribute("data-spec") || "";
      state.pendingDiagramSources.delete(sourceID);
      try {
        const svg = await renderVegaSpecToSVG(source);
        const card = buildDiagramCard("Vega-Lite", sanitizeSVG(svg));
        host.replaceWith(card);
      } catch (err) {
        const msg = err && err.message ? err.message : String(err);
        host.outerHTML = errorCardHTML("Vega-Lite error", msg, source);
      }
    }
  }

  /* ---------- Standalone Stage Helpers ---------- */

  function setStageMeta(text) {
    const meta = document.getElementById("vellum-stage-meta");
    if (!meta) return;
    if (!text) {
      meta.hidden = true;
      meta.textContent = "";
      return;
    }
    meta.textContent = text;
    meta.hidden = false;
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

  function clearStage() {
    const stage = document.getElementById("vellum-stage");
    const inner = document.getElementById("vellum-stage-inner");
    const old = stage.querySelector(".vellum-stage-message");
    if (old) old.remove();
    inner.innerHTML = "";
    state.standaloneSVG = "";
    setStageMeta("");
  }

  function showSVGOnStage(svgMarkup, metaText, title) {
    clearStage();
    const inner = document.getElementById("vellum-stage-inner");
    state.standaloneSVG = svgMarkup;
    state.standaloneTitle = title || "diagram";
    inner.innerHTML = svgMarkup;
    if (metaText) setStageMeta(metaText);
    stageController.fit();
    requestAnimationFrame(() => stageController.fit());
  }

  async function renderStandaloneMermaid(source) {
    clearStage();
    if (!window.mermaid) {
      showStageMessage(errorCardHTML("Mermaid unavailable", "Bundled Mermaid script failed to load.", source));
      return;
    }
    const id = `vellum-standalone-mmd-${++state.mermaidCounter}`;
    try {
      const result = await window.mermaid.render(id, source);
      showSVGOnStage(result.svg, "Mermaid", "mermaid-diagram");
    } catch (err) {
      const message = err && err.message ? err.message : String(err);
      showStageMessage(errorCardHTML("Mermaid syntax error", message, source));
    }
  }

  async function renderStandaloneVega(source) {
    clearStage();
    try {
      const svg = await renderVegaSpecToSVG(source);
      showSVGOnStage(sanitizeSVG(svg), "Vega-Lite", "vega-chart");
    } catch (err) {
      const msg = err && err.message ? err.message : String(err);
      showStageMessage(errorCardHTML("Vega-Lite error", msg, source));
    }
  }

  function renderStandaloneSVG(source) {
    const clean = sanitizeSVG(source);
    const measured = measureSVGMarkup(clean);
    showSVGOnStage(clean, `${Math.round(measured.w)} × ${Math.round(measured.h)} px`, "vector");
  }

  function setModeVisibility(mode) {
    state.mode = mode;
    document.body.dataset.mode = mode;
    const article = document.getElementById("vellum-article");
    const fm = document.getElementById("vellum-frontmatter");
    const stage = document.getElementById("vellum-stage");
    const isDiagram = DIAGRAM_MODES.has(mode);
    article.hidden = isDiagram;
    if (isDiagram) fm.hidden = true;
    stage.hidden = !isDiagram;
    const bgBtn = document.getElementById("vellum-stage-bg-btn");
    if (bgBtn) bgBtn.hidden = !isDiagram;
    updateReadingProgress();
  }

  /* ---------- Core Markdown Pipeline ---------- */

  function buildMarkedParser() {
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
          const srcID = `mmd-src-${++state.mermaidCounter}`;
          state.pendingDiagramSources.set(srcID, rawCode);
          return (
            `<div class="vellum-mermaid-host" data-source-id="${srcID}">` +
            `<div class="vellum-diagram-loading">Rendering Mermaid…</div>` +
            `</div>\n`
          );
        }
        if (rawLang === "vega-lite" || rawLang === "vega") {
          const srcID = `vega-src-${++state.vegaCounter}`;
          state.pendingDiagramSources.set(srcID, rawCode);
          return (
            `<div class="vellum-vega-host" data-source-id="${srcID}">` +
            `<div class="vellum-diagram-loading">Rendering Vega-Lite chart…</div>` +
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

        const langBadge = rawLang ? `<span class="vellum-code-lang">${escapeHTML(rawLang)}</span>` : "";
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
    const parser =
      typeof markedAPI.Marked === "function"
        ? new markedAPI.Marked({ gfm: true, breaks: false, renderer })
        : markedAPI;
    if (parser === markedAPI) {
      markedAPI.setOptions({ gfm: true, breaks: false });
      markedAPI.use({ renderer });
    }
    return { parser, tocItems };
  }

  async function renderMarkdownFragment(markdown, targetEl) {
    const { text, mathTokens } = extractMath(markdown);
    const { parser, tocItems } = buildMarkedParser();
    const rawHTML = parser.parse(text || "");
    targetEl.innerHTML = sanitizeHTML(rawHTML);
    renderMathPlaceholders(targetEl, mathTokens);
    transformCallouts(targetEl);
    wrapTables(targetEl);
    attachCodeButtons(targetEl);
    wireInteractiveCheckboxes(targetEl);
    await renderEmbeddedMermaid(targetEl);
    await renderEmbeddedVega(targetEl);
    return tocItems;
  }

  async function renderMarkdown(markdown, frontmatter, preserveScroll) {
    const scrollY = preserveScroll ? window.scrollY : 0;
    const article = document.getElementById("vellum-article");
    renderFrontmatter(frontmatter);
    const tocItems = await renderMarkdownFragment(markdown, article);
    hydrateCachedEmbeddedDiagrams();
    postMessage({ type: "toc", items: tocItems });

    if (state.studyMode) {
      applyStudyTransforms(article);
    }

    if (preserveScroll) {
      window.scrollTo({ top: scrollY, behavior: "instant" });
    }
    updateReadingProgress();
    postMessage({ type: "rendered", mode: "markdown" });
  }

  /* ---------- Standalone Format Renderers ---------- */

  async function renderNotebook(source) {
    const article = document.getElementById("vellum-article");
    renderFrontmatter([]);
    let nb;
    try {
      nb = JSON.parse(source);
    } catch (err) {
      article.innerHTML = errorCardHTML("Invalid Jupyter Notebook", err.message, source.slice(0, 1000));
      return;
    }

    const cells = Array.isArray(nb.cells) ? nb.cells : [];
    const metaKernel =
      (nb.metadata && nb.metadata.kernelspec && nb.metadata.kernelspec.display_name) ||
      (nb.metadata && nb.metadata.language_info && nb.metadata.language_info.name) ||
      "Python";
    const lang =
      (nb.metadata && nb.metadata.language_info && nb.metadata.language_info.name) || "python";

    article.innerHTML = `<div class="vellum-doc-banner"><span class="vellum-fm-pill"><span class="vellum-fm-key">kernel</span>${escapeHTML(metaKernel)}</span><span class="vellum-fm-pill"><span class="vellum-fm-key">cells</span>${cells.length}</span></div>`;

    const allTOC = [];
    for (let i = 0; i < cells.length; i++) {
      const cell = cells[i];
      const cellSource = Array.isArray(cell.source) ? cell.source.join("") : String(cell.source || "");
      const wrap = document.createElement("section");
      wrap.className = `vellum-ipynb-cell vellum-ipynb-${cell.cell_type || "raw"}`;

      if (cell.cell_type === "markdown") {
        const mdBody = document.createElement("div");
        wrap.appendChild(mdBody);
        article.appendChild(wrap);
        const cellTOC = await renderMarkdownFragment(cellSource, mdBody);
        allTOC.push(...cellTOC);
      } else if (cell.cell_type === "code") {
        const count = cell.execution_count != null ? String(cell.execution_count) : " ";
        let highlighted = escapeHTML(cellSource);
        if (window.hljs) {
          try {
            highlighted = window.hljs.getLanguage(lang)
              ? window.hljs.highlight(cellSource, { language: lang }).value
              : window.hljs.highlightAuto(cellSource).value;
          } catch (_) {}
        }
        wrap.innerHTML =
          `<div class="vellum-ipynb-input">` +
          `<div class="vellum-ipynb-prompt">In [${escapeHTML(count)}]:</div>` +
          `<div class="vellum-code-block"><div class="vellum-code-toolbar"><span class="vellum-code-lang">${escapeHTML(lang)}</span><button type="button" class="vellum-micro-btn" data-copy-code>Copy</button></div><pre><code class="hljs language-${escapeHTML(lang)}">${highlighted}</code></pre></div>` +
          `</div>`;

        const outputs = Array.isArray(cell.outputs) ? cell.outputs : [];
        if (outputs.length) {
          const outWrap = document.createElement("div");
          outWrap.className = "vellum-ipynb-outputs";
          for (const out of outputs) {
            const outEl = document.createElement("div");
            outEl.className = "vellum-ipynb-output";
            if (out.output_type === "stream") {
              const txt = Array.isArray(out.text) ? out.text.join("") : String(out.text || "");
              outEl.innerHTML = `<pre class="vellum-ipynb-stream">${escapeHTML(txt)}</pre>`;
            } else if (out.output_type === "error") {
              const tb = Array.isArray(out.traceback)
                ? out.traceback.join("\n").replace(/\u001b\[[0-9;]*m/g, "")
                : `${out.ename || "Error"}: ${out.evalue || ""}`;
              outEl.innerHTML = `<pre class="vellum-ipynb-error">${escapeHTML(tb)}</pre>`;
            } else if (out.data) {
              if (out.data["image/png"]) {
                const img = Array.isArray(out.data["image/png"]) ? out.data["image/png"].join("") : out.data["image/png"];
                outEl.innerHTML = `<img src="data:image/png;base64,${img.replace(/\s+/g, "")}" alt="Notebook output" />`;
              } else if (out.data["image/svg+xml"]) {
                const svg = Array.isArray(out.data["image/svg+xml"]) ? out.data["image/svg+xml"].join("") : out.data["image/svg+xml"];
                outEl.innerHTML = sanitizeSVG(svg);
              } else if (out.data["text/html"]) {
                const html = Array.isArray(out.data["text/html"]) ? out.data["text/html"].join("") : out.data["text/html"];
                outEl.innerHTML = `<div class="vellum-table-wrap">${sanitizeHTML(html)}</div>`;
              } else if (out.data["text/plain"]) {
                const txt = Array.isArray(out.data["text/plain"]) ? out.data["text/plain"].join("") : String(out.data["text/plain"]);
                outEl.innerHTML = `<pre class="vellum-ipynb-stream">${escapeHTML(txt)}</pre>`;
              }
            }
            outWrap.appendChild(outEl);
          }
          wrap.appendChild(outWrap);
        }
        attachCodeButtons(wrap);
        article.appendChild(wrap);
      } else {
        wrap.innerHTML = `<pre class="vellum-ipynb-stream">${escapeHTML(cellSource)}</pre>`;
        article.appendChild(wrap);
      }
    }
    postMessage({ type: "toc", items: allTOC });
    postMessage({ type: "rendered", mode: "ipynb" });
  }

  function renderJSONNode(value, keyLabel, path, depth) {
    if (value === null || typeof value !== "object") {
      let cls = "vellum-json-str";
      let display = JSON.stringify(value);
      if (typeof value === "number") cls = "vellum-json-num";
      else if (typeof value === "boolean") cls = "vellum-json-bool";
      else if (value === null) {
        cls = "vellum-json-null";
        display = "null";
      }
      const keyHTML = keyLabel !== null ? `<span class="vellum-json-key">${escapeHTML(keyLabel)}: </span>` : "";
      return `<div class="vellum-json-leaf" data-path="${escapeHTML(path)}">${keyHTML}<span class="${cls}">${escapeHTML(display)}</span></div>`;
    }

    const isArray = Array.isArray(value);
    const entries = isArray ? value.map((v, i) => [String(i), v]) : Object.entries(value);
    const summary = isArray ? `Array(${entries.length})` : `{ ${entries.length} keys }`;
    const openAttr = depth < 2 ? " open" : "";
    const keyHTML = keyLabel !== null ? `<span class="vellum-json-key">${escapeHTML(keyLabel)}: </span>` : "";
    const children = entries
      .map(([k, v]) => renderJSONNode(v, isArray ? `[${k}]` : k, `${path}.${k}`, depth + 1))
      .join("");

    return `<details class="vellum-json-node"${openAttr} data-path="${escapeHTML(path)}"><summary>${keyHTML}<span class="vellum-json-meta">${escapeHTML(summary)}</span></summary><div class="vellum-json-children">${children}</div></details>`;
  }

  function renderJSON(source) {
    const article = document.getElementById("vellum-article");
    renderFrontmatter([]);
    let parsed;
    try {
      parsed = JSON.parse(source);
    } catch (err) {
      article.innerHTML = errorCardHTML("JSON parse error", err.message, source.slice(0, 1500));
      return;
    }

    article.innerHTML =
      `<div class="vellum-inline-controls">` +
      `<input type="search" id="vellum-json-filter" placeholder="Filter keys or values…" />` +
      `<button type="button" class="vellum-micro-btn" data-json-action="expand">Expand All</button>` +
      `<button type="button" class="vellum-micro-btn" data-json-action="collapse">Collapse All</button>` +
      `<button type="button" class="vellum-micro-btn" data-json-action="copy">Copy Pretty</button>` +
      `</div>` +
      `<div class="vellum-json-tree">${renderJSONNode(parsed, null, "$", 0)}</div>`;

    const filterInput = article.querySelector("#vellum-json-filter");
    filterInput.addEventListener("input", () => {
      const q = filterInput.value.trim().toLowerCase();
      article.querySelectorAll(".vellum-json-leaf").forEach((leaf) => {
        const match = !q || leaf.textContent.toLowerCase().includes(q);
        leaf.hidden = !match;
        if (q && match) {
          let p = leaf.parentElement;
          while (p && p.classList) {
            if (p.tagName === "DETAILS") p.open = true;
            p = p.parentElement;
          }
        }
      });
    });

    article.querySelector(".vellum-inline-controls").addEventListener("click", (e) => {
      const btn = e.target.closest("button[data-json-action]");
      if (!btn) return;
      const action = btn.dataset.jsonAction;
      if (action === "expand") article.querySelectorAll(".vellum-json-node").forEach((d) => (d.open = true));
      if (action === "collapse") article.querySelectorAll(".vellum-json-node").forEach((d) => (d.open = false));
      if (action === "copy") copyText(JSON.stringify(parsed, null, 2), "Copied JSON");
    });

    postMessage({ type: "toc", items: [] });
    postMessage({ type: "rendered", mode: "json" });
  }

  function extractChatMessages(records) {
    const turns = [];
    for (let i = 0; i < records.length; i++) {
      const r = records[i];
      if (!r || typeof r !== "object") continue;
      if (Array.isArray(r.messages)) {
        for (const m of r.messages) {
          if (m && typeof m === "object" && (m.role || m.sender)) {
            turns.push({ ...m, _recordIndex: i });
          }
        }
      } else if (r.role && ("content" in r || "tool_calls" in r || "thinking" in r)) {
        turns.push({ ...r, _recordIndex: i });
      }
    }
    return turns;
  }

  async function renderJSONL(source) {
    const article = document.getElementById("vellum-article");
    renderFrontmatter([]);
    const lines = String(source || "")
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean);
    const records = [];
    let parseErrors = 0;
    for (const line of lines) {
      try {
        records.push(JSON.parse(line));
      } catch (_) {
        parseErrors++;
      }
    }

    const turns = extractChatMessages(records);
    const isChat = turns.length > 0 && !state.jsonlRawMode;

    article.innerHTML =
      `<div class="vellum-inline-controls">` +
      `<span class="vellum-fm-pill"><span class="vellum-fm-key">records</span>${records.length}</span>` +
      (parseErrors ? `<span class="vellum-fm-pill"><span class="vellum-fm-key">errors</span>${parseErrors}</span>` : "") +
      (turns.length
        ? `<button type="button" class="vellum-micro-btn" id="vellum-jsonl-toggle">${state.jsonlRawMode ? "Conversation View" : "Raw Records"}</button>`
        : "") +
      `<input type="search" id="vellum-jsonl-filter" placeholder="Filter records…" />` +
      `</div>` +
      `<div id="vellum-jsonl-body"></div>`;

    const toggleBtn = article.querySelector("#vellum-jsonl-toggle");
    if (toggleBtn) {
      toggleBtn.addEventListener("click", () => {
        state.jsonlRawMode = !state.jsonlRawMode;
        renderJSONL(source);
      });
    }

    const body = article.querySelector("#vellum-jsonl-body");
    if (isChat) {
      for (const turn of turns) {
        const role = String(turn.role || turn.sender || "message").toLowerCase();
        const card = document.createElement("div");
        card.className = `vellum-jsonl-turn vellum-role-${role.replace(/[^a-z]/g, "")}`;
        const header = document.createElement("div");
        header.className = "vellum-jsonl-role";
        header.textContent = role.toUpperCase();
        card.appendChild(header);

        if (turn.thinking) {
          const d = document.createElement("details");
          d.className = "vellum-jsonl-thinking";
          d.innerHTML = `<summary>Thinking</summary><pre>${escapeHTML(typeof turn.thinking === "string" ? turn.thinking : JSON.stringify(turn.thinking, null, 2))}</pre>`;
          card.appendChild(d);
        }

        if (turn.content != null && turn.content !== "") {
          const contentEl = document.createElement("div");
          contentEl.className = "vellum-jsonl-content";
          const txt = typeof turn.content === "string" ? turn.content : JSON.stringify(turn.content, null, 2);
          await renderMarkdownFragment(txt, contentEl);
          card.appendChild(contentEl);
        }

        if (Array.isArray(turn.tool_calls) && turn.tool_calls.length) {
          const d = document.createElement("details");
          d.className = "vellum-jsonl-tools";
          d.innerHTML = `<summary>Tool Calls (${turn.tool_calls.length})</summary><pre>${escapeHTML(JSON.stringify(turn.tool_calls, null, 2))}</pre>`;
          card.appendChild(d);
        }
        body.appendChild(card);
      }
    } else {
      const list = document.createElement("div");
      list.className = "vellum-json-tree";
      list.innerHTML = records
        .map((rec, i) => `<div class="vellum-jsonl-record"><span class="vellum-jsonl-idx">#${i + 1}</span>${renderJSONNode(rec, null, `$[${i}]`, 0)}</div>`)
        .join("");
      body.appendChild(list);
    }

    const filterInput = article.querySelector("#vellum-jsonl-filter");
    filterInput.addEventListener("input", () => {
      const q = filterInput.value.trim().toLowerCase();
      body.querySelectorAll(".vellum-jsonl-turn, .vellum-jsonl-record").forEach((el) => {
        el.hidden = Boolean(q && !el.textContent.toLowerCase().includes(q));
      });
    });

    postMessage({ type: "toc", items: [] });
    postMessage({ type: "rendered", mode: "jsonl" });
  }

  function parseCSV(text, delimiter) {
    const rows = [];
    let row = [];
    let field = "";
    let inQuotes = false;

    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      if (inQuotes) {
        if (ch === '"' && text[i + 1] === '"') {
          field += '"';
          i++;
        } else if (ch === '"') {
          inQuotes = false;
        } else {
          field += ch;
        }
      } else {
        if (ch === '"') {
          inQuotes = true;
        } else if (ch === delimiter) {
          row.push(field);
          field = "";
        } else if (ch === "\n") {
          row.push(field);
          rows.push(row);
          row = [];
          field = "";
        } else if (ch === "\r") {
          if (text[i + 1] === "\n") i++;
          row.push(field);
          rows.push(row);
          row = [];
          field = "";
        } else {
          field += ch;
        }
      }
    }
    if (field.length || row.length) {
      row.push(field);
      rows.push(row);
    }
    return rows.filter((r) => r.some((cell) => cell.trim() !== ""));
  }

  function renderCSV(source) {
    const article = document.getElementById("vellum-article");
    renderFrontmatter([]);
    const firstLine = (String(source || "").split(/\r?\n/)[0] || "");
    const delimiter = (firstLine.split("\t").length > firstLine.split(",").length) ? "\t" : ",";
    const rows = parseCSV(String(source || ""), delimiter);
    if (!rows.length) {
      article.innerHTML = `<p class="vellum-muted">Empty table.</p>`;
      return;
    }

    const headers = rows[0];
    const dataRows = rows.slice(1);
    let sortCol = -1;
    let sortAsc = true;
    let filterText = "";

    function formatStatNumber(n) {
      if (Math.abs(n - Math.round(n)) < 1e-9) return String(Math.round(n));
      return n.toFixed(2).replace(/\.?0+$/, "");
    }

    // Compute quick stats for first numeric columns
    const stats = [];
    for (let c = 0; c < headers.length; c++) {
      const nums = dataRows
        .map((r) => String(r[c] ?? "").trim().replace(/[$,%]/g, ""))
        .filter((s) => s !== "")
        .map((s) => Number(s))
        .filter((n) => Number.isFinite(n));
      if (nums.length >= Math.max(2, Math.floor(dataRows.length * 0.6))) {
        const min = Math.min(...nums);
        const max = Math.max(...nums);
        const avg = nums.reduce((a, b) => a + b, 0) / nums.length;
        stats.push(`${headers[c]}: ${formatStatNumber(min)}–${formatStatNumber(max)} (avg ${formatStatNumber(avg)})`);
      }
    }

    article.innerHTML =
      `<div class="vellum-inline-controls">` +
      `<span class="vellum-fm-pill"><span class="vellum-fm-key">rows</span>${dataRows.length}</span>` +
      `<span class="vellum-fm-pill"><span class="vellum-fm-key">cols</span>${headers.length}</span>` +
      `<input type="search" id="vellum-csv-filter" placeholder="Filter rows…" />` +
      `<button type="button" class="vellum-micro-btn" id="vellum-csv-copy-md">Copy as Markdown</button>` +
      `</div>` +
      (stats.length ? `<div class="vellum-csv-stats">${stats.slice(0, 4).map((s) => `<span>${escapeHTML(s)}</span>`).join("")}</div>` : "") +
      `<div class="vellum-table-wrap"><table class="vellum-csv-table"><thead><tr>` +
      headers.map((h, i) => `<th data-col="${i}">${escapeHTML(h)}<span class="vellum-sort-ind"></span></th>`).join("") +
      `</tr></thead><tbody></tbody></table></div>`;

    const tbody = article.querySelector("tbody");

    function getFilteredRows() {
      let out = dataRows;
      if (filterText) {
        const q = filterText.toLowerCase();
        out = out.filter((r) => r.some((cell) => String(cell).toLowerCase().includes(q)));
      }
      if (sortCol >= 0) {
        out = [...out].sort((a, b) => {
          const va = String(a[sortCol] ?? "");
          const vb = String(b[sortCol] ?? "");
          const na = Number(va.replace(/[$,%]/g, ""));
          const nb = Number(vb.replace(/[$,%]/g, ""));
          const cmp = Number.isFinite(na) && Number.isFinite(nb) && va !== "" && vb !== ""
            ? na - nb
            : va.localeCompare(vb, undefined, { numeric: true });
          return sortAsc ? cmp : -cmp;
        });
      }
      return out;
    }

    function drawRows() {
      const visible = getFilteredRows();
      tbody.innerHTML = visible
        .slice(0, 2000)
        .map((r) => `<tr>${headers.map((_, i) => `<td>${escapeHTML(r[i] ?? "")}</td>`).join("")}</tr>`)
        .join("");
      article.querySelectorAll("th").forEach((th, i) => {
        const ind = th.querySelector(".vellum-sort-ind");
        ind.textContent = i === sortCol ? (sortAsc ? " ↑" : " ↓") : "";
      });
    }

    article.querySelectorAll("th").forEach((th) => {
      th.addEventListener("click", () => {
        const col = Number(th.dataset.col);
        if (sortCol === col) sortAsc = !sortAsc;
        else {
          sortCol = col;
          sortAsc = true;
        }
        drawRows();
      });
    });

    article.querySelector("#vellum-csv-filter").addEventListener("input", (e) => {
      filterText = e.target.value.trim();
      drawRows();
    });

    article.querySelector("#vellum-csv-copy-md").addEventListener("click", () => {
      const visible = getFilteredRows().slice(0, 200);
      const md = [
        `| ${headers.map((h) => h.replace(/\|/g, "\\|")).join(" | ")} |`,
        `| ${headers.map(() => "---").join(" | ")} |`,
        ...visible.map((r) => `| ${headers.map((_, i) => String(r[i] ?? "").replace(/\|/g, "\\|")).join(" | ")} |`),
      ].join("\n");
      copyText(md, "Copied Markdown Table");
    });

    drawRows();
    postMessage({ type: "toc", items: [] });
    postMessage({ type: "rendered", mode: "csv" });
  }

  function renderDiff(source) {
    const article = document.getElementById("vellum-article");
    renderFrontmatter([]);
    const lines = String(source || "").split(/\r?\n/);
    const files = [];
    let current = null;

    for (const line of lines) {
      if (line.startsWith("diff --git ")) {
        if (current) files.push(current);
        const match = line.match(/b\/(.+)$/);
        current = { name: match ? match[1] : line, adds: 0, dels: 0, lines: [] };
      } else if (line.startsWith("--- ") && !current) {
        current = { name: line.slice(4), adds: 0, dels: 0, lines: [] };
      } else if (line.startsWith("+++ ") && current && current.lines.length === 0) {
        const clean = line.slice(4).replace(/^b\//, "");
        if (clean !== "/dev/null") current.name = clean;
      } else if (current) {
        if (line.startsWith("+") && !line.startsWith("+++")) current.adds++;
        else if (line.startsWith("-") && !line.startsWith("---")) current.dels++;
        current.lines.push(line);
      }
    }
    if (current) files.push(current);
    if (!files.length) {
      files.push({ name: "patch", adds: 0, dels: 0, lines });
    }

    const totalAdds = files.reduce((s, f) => s + f.adds, 0);
    const totalDels = files.reduce((s, f) => s + f.dels, 0);

    article.innerHTML =
      `<div class="vellum-doc-banner">` +
      `<span class="vellum-fm-pill"><span class="vellum-fm-key">files</span>${files.length}</span>` +
      `<span class="vellum-fm-pill vellum-diff-stat-add">+${totalAdds}</span>` +
      `<span class="vellum-fm-pill vellum-diff-stat-del">−${totalDels}</span>` +
      `</div>` +
      files
        .map((file, idx) => {
          let oldLn = 0;
          let newLn = 0;
          let inHunk = false;
          const rowsHTML = file.lines
            .map((l) => {
              let cls = "vellum-diff-ctx";
              let o = "";
              let n = "";
              const isMeta =
                !inHunk ||
                l.startsWith("--- ") ||
                l.startsWith("+++ ") ||
                l.startsWith("index ") ||
                l.startsWith("new file") ||
                l.startsWith("deleted file") ||
                l.startsWith("old mode") ||
                l.startsWith("new mode") ||
                l.startsWith("rename ") ||
                l.startsWith("similarity ") ||
                l.startsWith("\\ ");
              if (l.startsWith("@@")) {
                cls = "vellum-diff-hunk";
                inHunk = true;
                const m = l.match(/@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/);
                if (m) {
                  oldLn = Number(m[1]);
                  newLn = Number(m[2]);
                }
              } else if (isMeta) {
                cls = "vellum-diff-meta";
              } else if (l.startsWith("+") && !l.startsWith("+++")) {
                cls = "vellum-diff-add";
                n = String(newLn++);
              } else if (l.startsWith("-") && !l.startsWith("---")) {
                cls = "vellum-diff-del";
                o = String(oldLn++);
              } else {
                o = String(oldLn++);
                n = String(newLn++);
              }
              return `<div class="vellum-diff-line ${cls}"><span class="vellum-diff-ln">${o}</span><span class="vellum-diff-ln">${n}</span><span class="vellum-diff-code">${escapeHTML(l)}</span></div>`;
            })
            .join("");
          return (
            `<details class="vellum-diff-file" open id="diff-file-${idx}">` +
            `<summary><span class="vellum-diff-filename">${escapeHTML(file.name)}</span>` +
            `<span class="vellum-diff-counts"><span class="vellum-diff-stat-add">+${file.adds}</span> <span class="vellum-diff-stat-del">−${file.dels}</span></span></summary>` +
            `<div class="vellum-diff-body">${rowsHTML}</div>` +
            `</details>`
          );
        })
        .join("");

    const toc = files.map((f, i) => ({ id: `diff-file-${i}`, level: 2, title: f.name }));
    postMessage({ type: "toc", items: toc });
    postMessage({ type: "rendered", mode: "diff" });
  }

  /* ---------- Find with Match Counter ---------- */

  function clearFindHighlights() {
    document.querySelectorAll("mark.vellum-find-hit").forEach((mark) => {
      const parent = mark.parentNode;
      if (!parent) return;
      parent.replaceChild(document.createTextNode(mark.textContent || ""), mark);
      parent.normalize();
    });
    state.findHits = [];
    state.findActiveIndex = -1;
    state.findQuery = "";
  }

  function buildFindHighlights(query) {
    clearFindHighlights();
    state.findQuery = query;
    if (!query) return [];
    const root = document.getElementById("vellum-article");
    if (!root) return [];

    const qLower = query.toLowerCase();
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        if (!node.nodeValue || !node.nodeValue.trim()) return NodeFilter.FILTER_REJECT;
        const parent = node.parentElement;
        if (!parent || parent.closest("script, style, .vellum-code-toolbar, .vellum-diagram-toolbar")) {
          return NodeFilter.FILTER_REJECT;
        }
        return NodeFilter.FILTER_ACCEPT;
      },
    });

    const nodes = [];
    let current;
    while ((current = walker.nextNode())) nodes.push(current);

    const hits = [];
    for (const node of nodes) {
      const text = node.nodeValue;
      const lower = text.toLowerCase();
      let idx = lower.indexOf(qLower);
      if (idx === -1) continue;

      const frag = document.createDocumentFragment();
      let pos = 0;
      while (idx !== -1) {
        if (idx > pos) frag.appendChild(document.createTextNode(text.slice(pos, idx)));
        const mark = document.createElement("mark");
        mark.className = "vellum-find-hit";
        mark.textContent = text.slice(idx, idx + query.length);
        frag.appendChild(mark);
        hits.push(mark);
        pos = idx + query.length;
        idx = lower.indexOf(qLower, pos);
      }
      if (pos < text.length) frag.appendChild(document.createTextNode(text.slice(pos)));
      node.parentNode.replaceChild(frag, node);
    }

    state.findHits = hits;
    return hits;
  }

  /* ---------- Presentation Mode ---------- */

  function buildSlidesFromArticle() {
    const article = document.getElementById("vellum-article");
    const children = Array.from(article.children);
    const hasHR = children.some((el) => el.tagName === "HR");
    const groups = [[]];

    for (const el of children) {
      if (hasHR && el.tagName === "HR") {
        if (groups[groups.length - 1].length) groups.push([]);
        continue;
      }
      if (!hasHR && el.tagName === "H2" && groups[groups.length - 1].length) {
        groups.push([]);
      }
      groups[groups.length - 1].push(el.outerHTML);
    }
    return groups.filter((g) => g.length > 0).map((g) => g.join("\n"));
  }

  function goToSlide(idx) {
    if (!state.slides.length) return;
    state.slideIndex = Math.max(0, Math.min(state.slides.length - 1, idx));
    const content = document.getElementById("vellum-slide-content");
    const counter = document.getElementById("vellum-slide-counter");
    const fill = document.getElementById("vellum-slides-progress-fill");
    content.innerHTML = state.slides[state.slideIndex];
    counter.textContent = `${state.slideIndex + 1} / ${state.slides.length}`;
    fill.style.width = `${((state.slideIndex + 1) / state.slides.length) * 100}%`;
  }

  function setPresentationMode(enabled) {
    const overlay = document.getElementById("vellum-slides");
    state.presentationActive = Boolean(enabled);
    if (!enabled) {
      overlay.hidden = true;
      updateReadingProgress();
      return;
    }
    state.slides = buildSlidesFromArticle();
    if (!state.slides.length) return;
    overlay.hidden = false;
    goToSlide(0);
    updateReadingProgress();
  }

  /* ---------- Study / Active Recall Mode ---------- */

  function updateStudyStats() {
    const items = document.querySelectorAll(".vellum-cloze, .vellum-study-mask");
    const revealed = document.querySelectorAll(".vellum-cloze.is-revealed, .vellum-study-mask.is-revealed");
    const stats = document.getElementById("vellum-study-stats");
    if (stats) stats.textContent = `${revealed.length} / ${items.length} revealed`;
  }

  function applyStudyTransforms(article) {
    state.ankiCards = [];
    // Cloze tokens: {{c1::answer}} or {{c1::answer::hint}}
    const walker = document.createTreeWalker(article, NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        if (!node.nodeValue || !node.nodeValue.includes("{{c")) return NodeFilter.FILTER_REJECT;
        if (node.parentElement && node.parentElement.closest("pre, code")) return NodeFilter.FILTER_REJECT;
        return NodeFilter.FILTER_ACCEPT;
      },
    });
    const nodes = [];
    let n;
    while ((n = walker.nextNode())) nodes.push(n);

    const clozeRegex = /\{\{c(\d+)::([^:}]+?)(?:::([^}]+))?\}\}/g;
    for (const node of nodes) {
      const text = node.nodeValue;
      let match;
      let pos = 0;
      const frag = document.createDocumentFragment();
      while ((match = clozeRegex.exec(text))) {
        if (match.index > pos) frag.appendChild(document.createTextNode(text.slice(pos, match.index)));
        const answer = match[2].trim();
        const hint = match[3] ? match[3].trim() : "click to reveal";
        const span = document.createElement("span");
        span.className = "vellum-cloze";
        span.dataset.clozeAnswer = answer;
        span.dataset.clozeHint = hint;
        span.textContent = answer;
        span.title = hint;
        span.addEventListener("click", () => {
          span.classList.toggle("is-revealed");
          updateStudyStats();
        });
        frag.appendChild(span);
        const contextLine = text.replace(/\{\{c\d+::([^:}]+?)(?:::([^}]+))?\}\}/g, "[...]").trim();
        state.ankiCards.push({ front: contextLine, back: answer });
        pos = match.index + match[0].length;
      }
      if (pos < text.length) frag.appendChild(document.createTextNode(text.slice(pos)));
      node.parentNode.replaceChild(frag, node);
    }

    // Mask <details> blocks as flashcards in study mode
    article.querySelectorAll("details").forEach((d) => {
      if (d.closest(".vellum-diagram-error")) return;
      d.open = false;
      const summary = d.querySelector("summary");
      const clone = d.cloneNode(true);
      const cloneSum = clone.querySelector("summary");
      if (cloneSum) cloneSum.remove();
      if (summary && clone.textContent.trim()) {
        state.ankiCards.push({
          front: summary.textContent.trim(),
          back: clone.textContent.trim().replace(/\s+/g, " "),
        });
      }
    });

    updateStudyStats();
  }

  function setStudyMode(enabled) {
    state.studyMode = Boolean(enabled);
    const bar = document.getElementById("vellum-study-bar");
    document.body.dataset.studyMode = state.studyMode ? "true" : "false";
    if (bar) bar.hidden = !state.studyMode;
    if (state.mode === "markdown" && state.lastPayload) {
      renderMarkdown(state.lastPayload.markdown || "", state.lastPayload.frontmatter || [], true);
    }
  }

  function buildAnkiTSV() {
    return state.ankiCards
      .map((c) => `${c.front.replace(/[\t\n]/g, " ")}\t${c.back.replace(/[\t\n]/g, " ")}`)
      .join("\n");
  }

  /* ---------- Rich Text & Portable HTML Export ---------- */

  async function prepareRichTextHTML() {
    const fm = document.getElementById("vellum-frontmatter");
    const article = document.getElementById("vellum-article");
    const clone = article.cloneNode(true);

    clone.querySelectorAll(".vellum-code-toolbar, .vellum-diagram-toolbar, .vellum-diagram-badge, .vellum-heading-anchor, .katex-mathml, .vellum-inline-controls").forEach((el) => el.remove());

    const liveCards = Array.from(article.querySelectorAll(".vellum-diagram-card"));
    const cloneCards = Array.from(clone.querySelectorAll(".vellum-diagram-card"));
    for (let i = 0; i < cloneCards.length; i++) {
      const svg = liveCards[i]?.querySelector("svg");
      if (!svg) continue;
      try {
        const pngDataURL = await svgToPngDataURL(new XMLSerializer().serializeToString(svg), 2, "#ffffff");
        const img = document.createElement("img");
        img.src = pngDataURL;
        img.alt = "Diagram";
        img.style.maxWidth = "100%";
        img.style.height = "auto";
        img.style.margin = "16px 0";
        cloneCards[i].replaceWith(img);
      } catch (_) {}
    }

    const fmHTML = fm && !fm.hidden ? `<p style="color:#555;font-size:12px;">${fm.textContent}</p>` : "";
    const wrapped =
      `<div style="font-family:-apple-system,Helvetica,Arial,sans-serif;color:#1d1d1f;line-height:1.6;">` +
      fmHTML +
      clone.innerHTML +
      `</div>`;
    return { html: wrapped, plainText: article.innerText || "" };
  }

  async function inlineImages(root) {
    const imgs = Array.from(root.querySelectorAll("img"));
    for (const img of imgs) {
      const src = img.getAttribute("src") || "";
      if (!src || src.startsWith("data:")) continue;
      try {
        const res = await fetch(img.src);
        const blob = await res.blob();
        const dataURL = await new Promise((resolve) => {
          const reader = new FileReader();
          reader.onloadend = () => resolve(reader.result);
          reader.readAsDataURL(blob);
        });
        img.setAttribute("src", dataURL);
      } catch (_) {}
    }
  }

  async function fetchCSS(url) {
    try {
      const res = await fetch(url);
      if (!res.ok) return "";
      return await res.text();
    } catch (_) {
      return "";
    }
  }

  async function preparePortableHTML(title) {
    const [readerCSS, hljsCSS, katexCSS] = await Promise.all([
      fetchCSS("vellum://local/__app__/reader.css"),
      fetchCSS(
        isDarkLike()
          ? "vellum://local/__app__/vendor/github-dark.min.css"
          : "vellum://local/__app__/vendor/github.min.css"
      ),
      fetchCSS("vellum://local/__app__/vendor/katex/katex.min.css"),
    ]);

    const cleanedKatexCSS = katexCSS.replace(/@font-face\s*\{[^}]*\}/g, "");
    const articleClone = document.getElementById("vellum-article").cloneNode(true);
    const fmClone = document.getElementById("vellum-frontmatter").cloneNode(true);
    articleClone.querySelectorAll(".vellum-code-toolbar, .vellum-diagram-toolbar, .vellum-heading-anchor").forEach((el) => el.remove());
    await inlineImages(articleClone);

    const content = DIAGRAM_MODES.has(state.mode)
      ? `<div style="display:flex;justify-content:center;padding:40px;">${state.standaloneSVG}</div>`
      : `${fmClone.hidden ? "" : fmClone.outerHTML}${articleClone.outerHTML}`;

    return (
      `<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8" />\n` +
      `<meta name="viewport" content="width=device-width, initial-scale=1" />\n` +
      `<title>${escapeHTML(title || "Vellum Document")}</title>\n` +
      `<style>${hljsCSS}\n${cleanedKatexCSS}\n${readerCSS}</style>\n</head>\n` +
      `<body data-theme="${escapeHTML(state.theme)}" data-typography="${escapeHTML(state.typography)}">\n` +
      `<main class="vellum-root">${content}</main>\n</body>\n</html>`
    );
  }

  /* ---------- TTS ---------- */

  function extractReadableBlocks() {
    const article = document.getElementById("vellum-article");
    const nodes = Array.from(article.querySelectorAll("h1, h2, h3, h4, p, li, blockquote"));
    const blocks = [];
    nodes.forEach((el) => {
      if (el.closest(".vellum-code-block, .vellum-diagram-card, .vellum-diagram-error, pre")) return;
      const text = (el.innerText || "").trim();
      if (!text) return;
      const idx = blocks.length;
      el.dataset.ttsIndex = String(idx);
      blocks.push(text);
    });
    state.ttsBlocks = blocks;
    return blocks;
  }

  function highlightReadingBlock(index) {
    document.querySelectorAll(".vellum-tts-active").forEach((el) => el.classList.remove("vellum-tts-active"));
    if (index == null || index < 0) return;
    const el = document.querySelector(`[data-tts-index="${index}"]`);
    if (el) {
      el.classList.add("vellum-tts-active");
      el.scrollIntoView({ behavior: "smooth", block: "center" });
    }
  }

  /* ---------- Embedded Diagram Cache ---------- */

  function clearEmbeddedDiagramCache() {
    state.embeddedDiagrams.uml.clear();
    state.embeddedDiagrams.dot.clear();
    state.embeddedDiagrams.d2.clear();
  }

  function applyEmbeddedDiagram(kind, id, result) {
    const config = {
      uml: { hostClass: "vellum-uml-host", attr: "data-uml-id", label: "UML", errTitle: "UML render error", fallback: "Failed to render UML diagram." },
      dot: { hostClass: "vellum-dot-host", attr: "data-dot-id", label: "Graphviz", errTitle: "Graphviz render error", fallback: "Failed to render DOT diagram." },
      d2: { hostClass: "vellum-d2-host", attr: "data-d2-id", label: "D2", errTitle: "D2 render error", fallback: "Failed to render D2 diagram." },
    }[kind];
    if (!config) return;
    const host = document.querySelector(`.${config.hostClass}[${config.attr}="${CSS.escape(id)}"]`);
    if (!host) return;
    if (result && result.svg) {
      host.replaceWith(buildDiagramCard(config.label, result.svg));
    } else {
      host.outerHTML = errorCardHTML(config.errTitle, (result && result.errorMessage) || config.fallback, (result && result.source) || "");
    }
  }

  function hydrateCachedEmbeddedDiagrams() {
    for (const kind of ["uml", "dot", "d2"]) {
      const map = state.embeddedDiagrams[kind];
      for (const [id, result] of map.entries()) {
        applyEmbeddedDiagram(kind, id, result);
      }
    }
  }

  /* ---------- Public Reader API ---------- */

  window.VellumReader = {
    async renderPayload(payload) {
      closeLightbox();
      setPresentationMode(false);
      clearEmbeddedDiagramCache();
      state.studyMode = false;
      const studyBar = document.getElementById("vellum-study-bar");
      if (studyBar) studyBar.hidden = true;
      document.body.dataset.studyMode = "false";
      state.lastPayload = payload;
      state.jsonlRawMode = false;
      applyPreferences(payload.theme || "light", payload.typography || "sans", Boolean(payload.hideCodeBlocks));
      setModeVisibility(payload.mode || "markdown");

      if (payload.mode === "markdown") {
        await renderMarkdown(payload.markdown || "", payload.frontmatter || [], Boolean(payload.preserveScroll));
      } else if (payload.mode === "mermaid") {
        await renderStandaloneMermaid(payload.diagramSource || "");
        postMessage({ type: "rendered", mode: "mermaid" });
      } else if (payload.mode === "uml" || payload.mode === "graphviz" || payload.mode === "d2") {
        clearStage();
        showStageMessage(`<div class="vellum-diagram-loading">Rendering ${escapeHTML(payload.mode.toUpperCase())} diagram…</div>`);
      } else if (payload.mode === "svg") {
        renderStandaloneSVG(payload.diagramSource || "");
        postMessage({ type: "rendered", mode: "svg" });
      } else if (payload.mode === "vegalite") {
        await renderStandaloneVega(payload.diagramSource || "");
        postMessage({ type: "rendered", mode: "vegalite" });
      } else if (payload.mode === "ipynb") {
        await renderNotebook(payload.rawText || "");
      } else if (payload.mode === "json") {
        renderJSON(payload.rawText || "");
      } else if (payload.mode === "jsonl") {
        await renderJSONL(payload.rawText || "");
      } else if (payload.mode === "csv") {
        renderCSV(payload.rawText || "");
      } else if (payload.mode === "diff") {
        renderDiff(payload.rawText || "");
      }
    },

    setEmbeddedUML(id, result) {
      state.embeddedDiagrams.uml.set(id, result);
      applyEmbeddedDiagram("uml", id, result);
    },

    setEmbeddedDOT(id, result) {
      state.embeddedDiagrams.dot.set(id, result);
      applyEmbeddedDiagram("dot", id, result);
    },

    setEmbeddedD2(id, result) {
      state.embeddedDiagrams.d2.set(id, result);
      applyEmbeddedDiagram("d2", id, result);
    },

    setStandaloneUML(result) {
      if (result && result.svg) {
        showSVGOnStage(result.svg, "PlantUML", "uml-diagram");
      } else {
        clearStage();
        showStageMessage(errorCardHTML("UML render error", (result && result.errorMessage) || "Failed to render UML diagram.", (result && result.source) || ""));
      }
      postMessage({ type: "rendered", mode: "uml" });
    },

    setStandaloneDOT(result) {
      if (result && result.svg) {
        showSVGOnStage(result.svg, "Graphviz DOT", "dot-diagram");
      } else {
        clearStage();
        showStageMessage(errorCardHTML("Graphviz render error", (result && result.errorMessage) || "Failed to render DOT diagram.", (result && result.source) || ""));
      }
      postMessage({ type: "rendered", mode: "graphviz" });
    },

    setStandaloneD2(result) {
      if (result && result.svg) {
        showSVGOnStage(result.svg, "D2", "d2-diagram");
      } else {
        clearStage();
        showStageMessage(errorCardHTML("D2 render error", (result && result.errorMessage) || "Failed to render D2 diagram.", (result && result.source) || ""));
      }
      postMessage({ type: "rendered", mode: "d2" });
    },

    async setTheme(theme) {
      const wasDark = isDarkLike();
      applyPreferences(theme, state.typography, state.hideCodeBlocks);
      if (wasDark !== isDarkLike()) {
        clearEmbeddedDiagramCache();
      }
      if (state.lastPayload) {
        state.lastPayload.theme = state.theme;
        if (state.mode === "markdown") {
          await renderMarkdown(state.lastPayload.markdown || "", state.lastPayload.frontmatter || [], true);
        } else if (state.mode === "mermaid") {
          await renderStandaloneMermaid(state.lastPayload.diagramSource || "");
        } else if (state.mode === "vegalite") {
          await renderStandaloneVega(state.lastPayload.diagramSource || "");
        }
      }
    },

    setPreferences(prefs) {
      applyPreferences(prefs.theme || state.theme, prefs.typography || state.typography, prefs.hideCodeBlocks);
    },

    scrollToHeading(id) {
      const el = document.getElementById(id);
      if (el) el.scrollIntoView({ behavior: "smooth", block: "start" });
    },

    find(query, backwards) {
      if (!query) {
        clearFindHighlights();
        postMessage({ type: "findResults", current: 0, total: 0 });
        return { current: 0, total: 0 };
      }
      if (query !== state.findQuery || !state.findHits.length) {
        buildFindHighlights(query);
        state.findActiveIndex = -1;
      }
      const total = state.findHits.length;
      if (!total) {
        postMessage({ type: "findResults", current: 0, total: 0 });
        return { current: 0, total: 0 };
      }
      state.findHits.forEach((h) => h.classList.remove("vellum-find-active"));
      if (backwards) {
        state.findActiveIndex = state.findActiveIndex <= 0 ? total - 1 : state.findActiveIndex - 1;
      } else {
        state.findActiveIndex = (state.findActiveIndex + 1) % total;
      }
      const active = state.findHits[state.findActiveIndex];
      active.classList.add("vellum-find-active");
      active.scrollIntoView({ behavior: "smooth", block: "center" });
      postMessage({ type: "findResults", current: state.findActiveIndex + 1, total });
      return { current: state.findActiveIndex + 1, total };
    },

    clearFind() {
      clearFindHighlights();
      postMessage({ type: "findResults", current: 0, total: 0 });
    },

    fitStage() {
      stageController.fit();
    },

    setPresentationMode,
    setStudyMode,
    exportAnkiTSV: buildAnkiTSV,
    prepareRichTextHTML,
    preparePortableHTML,
    extractReadableBlocks,
    highlightReadingBlock,
    showToast,
  };
})();
