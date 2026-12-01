/* Koovu landing page: live demos, liquid-glass refraction, download counter and waitlist. */
(() => {
  "use strict";

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];
  const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const finePointer = matchMedia("(hover: hover) and (pointer: fine)").matches;
  const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

  /* ------------------------------------------------------------ stars */
  const stars = $(".stars");
  if (stars) {
    const frag = document.createDocumentFragment();
    for (let i = 0; i < 110; i++) {
      const s = document.createElement("i");
      const size = 1 + Math.random() * 1.6;
      s.style.cssText = `left:${Math.random() * 100}%;top:${Math.random() * 100}%;width:${size}px;height:${size}px;opacity:${0.25 + Math.random() * 0.7}`;
      if (i % 4 === 0) { s.className = "tw"; s.style.animationDelay = `${-Math.random() * 4}s`; }
      frag.appendChild(s);
    }
    stars.appendChild(frag);
  }

  /* ------------------------------------------------------------ waveform bars
     Same maths as the LiveBars view in the iOS app. */
  const barSets = [];
  function sizeBars(b) {
    const rect = b.canvas.getBoundingClientRect();
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    b.w = rect.width; b.h = rect.height;
    b.canvas.width = Math.max(1, Math.round(rect.width * dpr));
    b.canvas.height = Math.max(1, Math.round(rect.height * dpr));
    b.ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  function addBars(canvas, isActive) {
    if (!canvas) return null;
    const b = { canvas, ctx: canvas.getContext("2d"), isActive, level: reduced ? 0.85 : 0, visible: true, w: 0, h: 0 };
    sizeBars(b);
    barSets.push(b);
    return b;
  }
  function drawBars(b, t) {
    const { ctx, w, h } = b;
    if (!w || !h) return;
    const width = 3, gap = 3.5;
    const count = Math.max(1, Math.floor((w + gap) / (width + gap)));
    const offset = (w - (count * (width + gap) - gap)) / 2;
    if (!reduced) b.level += ((b.isActive() ? 1 : 0) - b.level) * 0.14;
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = `rgba(255,255,255,${0.3 + 0.58 * b.level})`;
    ctx.beginPath();
    for (let i = 0; i < count; i++) {
      const wave = Math.abs(Math.sin(t * 5.2 + i * 0.55) * 0.6 + Math.sin(t * 2.4 + i * 1.7) * 0.4);
      const envelope = 0.3 + 0.7 * Math.sin((i / Math.max(count - 1, 1)) * Math.PI);
      const height = 3 + wave * envelope * (h - 3) * b.level;
      const x = offset + i * (width + gap), y = (h - height) / 2;
      if (ctx.roundRect) ctx.roundRect(x, y, width, height, width / 2); else ctx.rect(x, y, width, height);
    }
    ctx.fill();
  }

  /* ------------------------------------------------------------ hero demo */
  const HERO = [
    { app: "Messages", lang: "English", text: "Running ten minutes late. Start without me and I'll catch up." },
    { app: "Mail", lang: "English", text: "Can you send the final deck by Friday? Thanks!" },
    { app: "WhatsApp", lang: "Español", text: "¿Cenamos a las ocho? Yo reservo la mesa." },
    { app: "Slack", lang: "Tanglish", text: "Seri da, naan will push the fix aprom. Meeting mudinjadhum, I'll ping you." },
    { app: "Notes", lang: "Français", text: "Idée : lancer la bêta le 12, avec dix premiers clients." },
  ];
  const CYCLE = 6.5;
  const hero = {
    card: $(".hero-card"), typed: $("#hc-typed"), state: $("#hc-state"), ctx: $("#hc-ctx"),
    sample: -1, count: -1, speaking: true,
  };
  function heroTick(t) {
    if (!hero.card) return;
    const index = Math.floor(t / CYCLE) % HERO.length;
    const sample = HERO[index];
    const count = clamp(Math.floor(((t % CYCLE) - 0.6) * 32), 0, sample.text.length);
    if (index !== hero.sample) {
      hero.sample = index; hero.count = -1;
      hero.ctx.textContent = `${sample.app} · ${sample.lang}`;
    }
    if (count !== hero.count) {
      hero.count = count;
      hero.typed.textContent = sample.text.slice(0, count);
      const speaking = count < sample.text.length;
      if (speaking !== hero.speaking || hero.count === 0) {
        hero.speaking = speaking;
        hero.card.classList.toggle("done", !speaking);
        hero.state.textContent = speaking ? "LISTENING" : "TYPED";
      }
    }
  }
  addBars($("#hero-bars"), () => hero.speaking);

  /* ------------------------------------------------------------ feature demos
     Raw script markup:  [word] gets struck out by the next {spoken cue};
     {cue} is something you say to Koovu, not text;  ~um~ is a filler that evaporates. */
  const SCENES = [
    { app: "Slack", title: "#launch", lang: "English",
      raw: "hey team the launch is moving to [Tuesday] {no wait} [Wednesday] {actually, scratch that} Thursday at ten",
      out: "<p>Hey team, the launch is moving to <b>Thursday at 10</b>.</p>",
      note: "Two U-turns. Koovu only typed where you ended up." },
    { app: "Notes", title: "Trip plan", lang: "English",
      raw: "for the trip Ravi will book the hotel Priya will handle the car ~um~ I will bring the food let's leave at six {make it a bullet list}",
      out: "<p>For the trip:</p><ul><li>Ravi will book the hotel.</li><li>Priya will handle the car.</li><li>I will bring the food.</li></ul><p>Let's leave at six.</p>",
      note: "You listed things, so it wrote a list." },
    { app: "Mail", title: "New Message", lang: "English",
      head: "<p><b>To:</b> Priya</p><p><b>Subject:</b> Q4 deck</p>",
      raw: "hi Priya ~um~ thanks for the deck can you send the final numbers by Friday ~uh~ thanks Yogesh",
      out: "<p>Hi Priya,</p><p>Thanks for the deck. Can you send the final numbers by Friday?</p><p>Thanks,<br>Yogesh</p>",
      note: "It saw the Mail window, so it wrote an email." },
    { app: "WhatsApp", title: "Design team", lang: "தமிழ் → English",
      raw: "naalaikku meeting-ku varen konjam late aagum",
      out: "<p>I'll come to the meeting tomorrow. I might be a little late.</p>",
      note: "Spoken in Tamil. Sent in English." },
    { app: "Messages", title: "Arjun", lang: "English",
      raw: "dude the build failed again I am so so done lol ~um~ call me",
      out: "<p>Dude, the build failed again. I am so, so done lol. Call me.</p>",
      note: "Commas added. Personality left exactly where it was." },
    { app: "Slack", title: "#release", lang: "English",
      raw: "ping Yokesh about the kuvu release",
      out: '<p>Ping <span class="fix" data-to="Yogesh">Yokesh</span> about the <span class="fix" data-to="Koovu">Kuvu</span> release.</p>',
      note: "You fixed it once. Koovu added both to your dictionary." },
  ];

  const stage = {
    el: $("#stage"), raw: $("#raw"), out: $("#out"), note: $("#note"), head: $("#doc-head"),
    app: $("#win-app"), title: $("#win-title"), lang: $("#win-lang"), status: $("#stage-st"), win: $("#win"),
    tabs: $$(".tab"), run: 0, index: 0, visible: false, speaking: false, started: false,
  };
  const CANCELLED = Symbol("cancelled");

  function tokenize(raw) {
    const tokens = [];
    raw.replace(/\[([^\]]+)\]|\{([^}]+)\}|~([^~]+)~|(\S+)/g, (_, kill, cue, fill, word) => {
      tokens.push(kill ? { text: kill, kind: "kill" } : cue ? { text: cue, kind: "cue" }
        : fill ? { text: fill, kind: "fill" } : { text: word, kind: "word" });
    });
    return tokens;
  }

  function collapse(span) {
    span.style.width = `${span.offsetWidth}px`;
    requestAnimationFrame(() => requestAnimationFrame(() => span.classList.add("shut")));
  }

  function setScene(index) {
    const scene = SCENES[index];
    stage.index = index;
    stage.tabs.forEach((tab, i) => {
      const on = i === index;
      tab.setAttribute("aria-selected", on);
      tab.tabIndex = on ? 0 : -1;
      tab.style.setProperty("--p", "0%");
      if (on && tab.parentElement.scrollWidth > tab.parentElement.clientWidth) {
        tab.parentElement.scrollTo({ left: tab.offsetLeft - (tab.parentElement.clientWidth - tab.offsetWidth) / 2, behavior: reduced ? "auto" : "smooth" });
      }
    });
    stage.win.setAttribute("aria-labelledby", `tab-${index}`);
    stage.app.textContent = scene.app;
    stage.title.textContent = scene.title;
    stage.lang.textContent = scene.lang;
    stage.head.innerHTML = scene.head || "";
    stage.raw.textContent = "";
    stage.raw.classList.remove("gone");
    stage.out.classList.remove("show");
    stage.out.innerHTML = "";
    stage.note.classList.remove("show");
    return scene;
  }

  function fillOut(scene) {
    stage.out.innerHTML = scene.out;
    $$("p, li", stage.out).forEach((el, i) => el.style.setProperty("--i", i));
    $$(":scope > ul, :scope > ol", stage.out).forEach(list => list.style.setProperty("--i", 0));
  }

  function learnedChip(from, to) {
    let tray = $(".learned", stage.out);
    if (!tray) { tray = document.createElement("div"); tray.className = "learned"; stage.out.appendChild(tray); }
    const chip = document.createElement("span");
    chip.innerHTML = `<i>Learned</i>${from} → ${to}`;
    tray.appendChild(chip);
  }

  /* Finished state with no motion: used for reduced-motion visitors. */
  function showStatic(index) {
    stage.run++;
    const scene = setScene(index);
    fillOut(scene);
    $$(".fix", stage.out).forEach(fix => {
      const from = fix.textContent; fix.textContent = fix.dataset.to; fix.classList.add("fixed");
      learnedChip(from, fix.dataset.to);
    });
    stage.out.classList.add("show");
    stage.status.textContent = "Typed";
    stage.note.textContent = scene.note;
    stage.note.classList.add("show");
    stage.tabs[index].style.setProperty("--p", "100%");
  }

  async function play(index) {
    if (reduced) return showStatic(index);
    const run = ++stage.run;
    const scene = setScene(index);
    const tab = stage.tabs[index];
    const progress = p => tab.style.setProperty("--p", `${p}%`);
    // Waits, then holds while the stage is off screen, and bails out if another scene took over.
    const wait = async ms => {
      await sleep(ms);
      while (run === stage.run && (!stage.visible || document.hidden)) await sleep(250);
      if (run !== stage.run) throw CANCELLED;
    };

    try {
      stage.status.textContent = "Listening";
      stage.speaking = false;
      await wait(450);
      stage.speaking = true;

      const tokens = tokenize(scene.raw);
      const pendingKills = [];
      for (let i = 0; i < tokens.length; i++) {
        const { text, kind } = tokens[i];
        const span = document.createElement("span");
        span.className = `w ${kind}`;
        span.textContent = text;
        stage.raw.appendChild(span);
        if (kind === "kill") pendingKills.push(span);
        if (kind === "cue") {
          pendingKills.splice(0).forEach(dead => { dead.classList.add("dead"); setTimeout(() => collapse(dead), 520); });
          setTimeout(() => { span.classList.add("evap"); setTimeout(() => collapse(span), 300); }, 900);
        }
        if (kind === "fill") setTimeout(() => { span.classList.add("evap"); setTimeout(() => collapse(span), 300); }, 480);
        progress(((i + 1) / tokens.length) * 62);
        await wait(kind === "cue" ? 620 : 125 + text.length * 24);
      }
      stage.speaking = false;

      await wait(520);
      stage.status.textContent = "Polishing";
      stage.raw.classList.add("gone");
      progress(70);
      await wait(460);

      fillOut(scene);
      requestAnimationFrame(() => requestAnimationFrame(() => stage.out.classList.add("show")));
      stage.status.textContent = "Typed";
      progress(78);
      await wait(700 + $$("p, li", stage.out).length * 90);

      // The dictionary demo: the visitor watches two misheard words get fixed by hand, once.
      const fixes = $$(".fix", stage.out);
      if (fixes.length) {
        stage.status.textContent = "Learning";
        for (const fix of fixes) {
          const from = fix.textContent, to = fix.dataset.to;
          fix.classList.add("editing");
          await wait(520);
          for (let n = from.length - 1; n >= 0; n--) { fix.textContent = from.slice(0, n) || "\u200b"; await wait(45); }
          for (let n = 1; n <= to.length; n++) { fix.textContent = to.slice(0, n); await wait(70); }
          fix.classList.remove("editing"); fix.classList.add("fixed");
          learnedChip(from, to);
          await wait(420);
        }
        stage.status.textContent = "Learned";
      }

      stage.note.textContent = scene.note;
      stage.note.classList.add("show");
      progress(86);
      await wait(1400); progress(93);
      await wait(1400); progress(100);
      await wait(1200);
      play((index + 1) % SCENES.length);
    } catch (err) {
      if (err !== CANCELLED) throw err;
    }
  }

  stage.tabs.forEach((tab, i) => {
    tab.addEventListener("click", () => { stage.started = true; play(i); });
    tab.addEventListener("keydown", e => {
      const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key];
      if (!step) return;
      e.preventDefault();
      const next = (i + step + SCENES.length) % SCENES.length;
      stage.tabs[next].focus();
      stage.started = true;
      play(next);
    });
  });
  addBars($("#stage-bars"), () => stage.speaking);

  /* ------------------------------------------------------------ one animation loop */
  let loopOn = false;
  function frame(now) {
    const t = now / 1000;
    let any = false;
    if (hero.visible !== false) { heroTick(t); any = true; }
    for (const b of barSets) if (b.visible) { drawBars(b, t); any = true; }
    if (any && !document.hidden) requestAnimationFrame(frame); else loopOn = false;
  }
  function kick() { if (!loopOn && !reduced) { loopOn = true; requestAnimationFrame(frame); } }
  document.addEventListener("visibilitychange", kick);

  if (reduced) {
    // One still frame: a finished sentence and a resting wave.
    hero.typed.textContent = HERO[0].text;
    hero.card.classList.add("done");
    hero.state.textContent = "TYPED";
    barSets.forEach(b => drawBars(b, 1.3));
  }

  /* ------------------------------------------------------------ observers */
  const seen = new IntersectionObserver(entries => entries.forEach(entry => {
    if (entry.isIntersecting) { entry.target.classList.add("in"); seen.unobserve(entry.target); }
  }), { threshold: 0.14, rootMargin: "0px 0px -6% 0px" });
  $$(".rv, .dawn").forEach(el => seen.observe(el));

  const onScreen = new IntersectionObserver(entries => entries.forEach(entry => {
    const el = entry.target, visible = entry.isIntersecting;
    if (el === hero.card) hero.visible = visible;
    if (el === stage.win) {
      stage.visible = visible;
      if (visible && !stage.started) { stage.started = true; play(0); }
    }
    const set = barSets.find(b => b.canvas === el);
    if (set) set.visible = visible;
    if (visible) kick();
  }), { threshold: 0.05 });
  [hero.card, stage.win, ...barSets.map(b => b.canvas)].filter(Boolean).forEach(el => onScreen.observe(el));

  /* ------------------------------------------------------------ pointer light and hero parallax */
  if (finePointer && !reduced) {
    const heroEl = $(".hero");
    let queued = null;
    document.addEventListener("pointermove", e => {
      queued = e;
      requestAnimationFrame(() => {
        if (!queued) return;
        const ev = queued; queued = null;
        const glass = ev.target.closest && ev.target.closest(".lg");
        if (glass) {
          const r = glass.getBoundingClientRect();
          glass.style.setProperty("--mx", `${ev.clientX - r.left}px`);
          glass.style.setProperty("--my", `${ev.clientY - r.top}px`);
        }
        if (heroEl && window.scrollY < heroEl.offsetHeight) {
          heroEl.style.setProperty("--px", ((ev.clientX / window.innerWidth) * 2 - 1).toFixed(3));
          heroEl.style.setProperty("--py", ((ev.clientY / window.innerHeight) * 2 - 1).toFixed(3));
        }
      });
    }, { passive: true });
  }

  /* ------------------------------------------------------------ liquid glass refraction
     Chromium can run an SVG filter on the backdrop. For each [data-refract] surface we draw a
     displacement map the exact size of the element: flat in the middle, bending inward along
     the rim, the way a thick piece of glass bends what's behind it. Other browsers keep the
     frosted version from the stylesheet. */
  const canRefract = !!window.chrome && finePointer && !reduced
    && window.CSS && CSS.supports("backdrop-filter", "url(#x)");
  if (canRefract) {
    const defs = $("#lg-defs");
    const NS = "http://www.w3.org/2000/svg";
    let serial = 0;

    const build = el => {
      const w = Math.round(el.offsetWidth), h = Math.round(el.offsetHeight);
      if (w < 8 || h < 8) return;
      const radius = Math.min(parseFloat(getComputedStyle(el).borderTopLeftRadius) || 0, w / 2, h / 2);
      const bezel = Math.min(+el.dataset.bezel || 24, w / 2, h / 2);
      const canvas = document.createElement("canvas");
      canvas.width = w; canvas.height = h;
      const ctx = canvas.getContext("2d");
      const image = ctx.createImageData(w, h);
      const data = image.data;
      const hw = w / 2, hh = h / 2;
      for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
          const px = x + 0.5 - hw, py = y + 0.5 - hh;
          const qx = Math.abs(px) - (hw - radius), qy = Math.abs(py) - (hh - radius);
          let inside, nx = 0, ny = 0;               // distance in from the rim, and the rim's outward normal
          if (qx > 0 && qy > 0) {
            const len = Math.hypot(qx, qy) || 1;
            inside = radius - len; nx = (qx / len) * Math.sign(px); ny = (qy / len) * Math.sign(py);
          } else if (qx > qy) { inside = radius - qx; nx = Math.sign(px); }
          else { inside = radius - qy; ny = Math.sign(py); }
          const i = (y * w + x) * 4;
          let dx = 0, dy = 0;
          if (inside >= 0 && inside < bezel) {
            const t = 1 - inside / bezel;
            const bend = t * t * (0.35 + 0.65 * t);  // gentle at first, steep at the very edge
            dx = -nx * bend; dy = -ny * bend;
          }
          data[i] = 128 + dx * 127; data[i + 1] = 128 + dy * 127; data[i + 2] = 128; data[i + 3] = 255;
        }
      }
      ctx.putImageData(image, 0, 0);

      if (!el._lg) {
        const id = `lg-refract-${++serial}`;
        const filter = document.createElementNS(NS, "filter");
        filter.setAttribute("id", id);
        filter.setAttribute("color-interpolation-filters", "sRGB");
        filter.setAttribute("filterUnits", "userSpaceOnUse");
        filter.setAttribute("primitiveUnits", "userSpaceOnUse");
        const map = document.createElementNS(NS, "feImage");
        map.setAttribute("result", "map");
        map.setAttribute("preserveAspectRatio", "none");
        const displace = document.createElementNS(NS, "feDisplacementMap");
        displace.setAttribute("in", "SourceGraphic");
        displace.setAttribute("in2", "map");
        displace.setAttribute("xChannelSelector", "R");
        displace.setAttribute("yChannelSelector", "G");
        displace.setAttribute("scale", el.dataset.refract || 44);
        filter.append(map, displace);
        defs.appendChild(filter);
        el._lg = { id, filter, map };
      }
      const { id, filter, map } = el._lg;
      for (const node of [filter, map]) {
        node.setAttribute("x", 0); node.setAttribute("y", 0);
        node.setAttribute("width", w); node.setAttribute("height", h);
      }
      map.setAttribute("href", canvas.toDataURL());
      const value = `url(#${id}) blur(${el.dataset.blur || 6}px) saturate(175%)`;
      el.style.backdropFilter = value;
    };

    const pending = new Set();
    let timer = 0;
    const resize = new ResizeObserver(entries => {
      entries.forEach(entry => pending.add(entry.target));
      clearTimeout(timer);
      timer = setTimeout(() => { pending.forEach(build); pending.clear(); }, 120);
    });
    $$("[data-refract]").forEach(el => resize.observe(el));
  }

  /* ------------------------------------------------------------ the chequered floor at dawn */
  const floor = $("#floor");
  function drawFloor() {
    if (!floor) return;
    const rect = floor.getBoundingClientRect();
    const W = rect.width, H = rect.height;
    if (!W || !H) return;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    floor.width = Math.round(W * dpr); floor.height = Math.round(H * dpr);
    const g = floor.getContext("2d");
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    const base = g.createLinearGradient(0, 0, 0, H);
    base.addColorStop(0, "#c2566b"); base.addColorStop(0.18, "#5a2456"); base.addColorStop(1, "#0b0718");
    g.fillStyle = base; g.fillRect(0, 0, W, H);

    const focal = H * 1.15, tile = 0.5, near = focal / H, cx = W / 2;
    const mix = (a, b, t) => Math.round(a + (b - a) * t);
    for (let row = 0; row < 70; row++) {
      const z1 = near + row * tile, z2 = z1 + tile;
      const y1 = focal / z1, y2 = focal / z2;      // near edge, far edge (0 = horizon)
      if (y1 < 0.6) break;
      const s1 = (tile * focal) / z1, s2 = (tile * focal) / z2;
      const glow = Math.pow(1 - y1 / H, 1.6);
      g.fillStyle = `rgb(${mix(52, 255, glow)},${mix(28, 178, glow)},${mix(84, 140, glow)})`;
      const span = Math.ceil(W / 2 / s2) + 1;
      g.beginPath();
      for (let col = -span; col < span; col++) {
        if ((row + col) & 1) continue;
        g.moveTo(cx + col * s1, y1); g.lineTo(cx + (col + 1) * s1, y1);
        g.lineTo(cx + (col + 1) * s2, y2); g.lineTo(cx + col * s2, y2);
        g.closePath();
      }
      g.fill();
    }
  }
  drawFloor();

  let resizeTimer = 0;
  window.addEventListener("resize", () => {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(() => { barSets.forEach(sizeBars); drawFloor(); if (reduced) barSets.forEach(b => drawBars(b, 1.3)); }, 150);
  });

  /* ------------------------------------------------------------ download counter (Supabase) */
  const SB_URL = "https://kvvdscjpyvodmnuuqwul.supabase.co";
  const SB_KEY = "sb_publishable_7oxx8MZkg643zsF2Uj5BIw_9PodxF8i";
  const SB_HEADERS = { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}`, "Content-Type": "application/json" };
  const counters = [$("#count"), $("#count2")].filter(Boolean);
  const setCount = n => counters.forEach(el => { el.textContent = (n || 10).toLocaleString("en-US"); });

  (async () => {
    try {
      const res = await fetch(`${SB_URL}/rest/v1/stats?key=eq.downloads&select=count`, { headers: SB_HEADERS });
      if (!res.ok) throw new Error("stats fetch failed");
      const rows = await res.json();
      setCount(rows[0]?.count ?? 10);
    } catch (_) { setCount(10); }
  })();

  async function bumpCount() {
    try {
      const res = await fetch(`${SB_URL}/functions/v1/increment-downloads`, { method: "POST", headers: SB_HEADERS });
      if (res.ok) setCount((await res.json()).count);
    } catch (_) { /* the download still goes ahead */ }
  }

  /* ------------------------------------------------------------ install modal */
  const modal = $("#install-modal"), confirm = $("#dl-confirm");
  const SEEN_KEY = "koovu-install-seen";
  const hasSeen = () => { try { return !!localStorage.getItem(SEEN_KEY); } catch (_) { return true; } };
  let opener = null;
  function openModal(href) {
    opener = document.activeElement;
    confirm.href = href;
    modal.classList.add("open");
    modal.setAttribute("aria-hidden", "false");
    confirm.focus();
  }
  function closeModal() {
    modal.classList.remove("open");
    modal.setAttribute("aria-hidden", "true");
    if (opener) opener.focus();
  }
  $("#modal-close").addEventListener("click", closeModal);
  modal.addEventListener("click", e => { if (e.target === modal) closeModal(); });
  document.addEventListener("keydown", e => { if (e.key === "Escape" && modal.classList.contains("open")) closeModal(); });
  $$("[data-dl]").forEach(link => link.addEventListener("click", e => {
    if (!hasSeen()) { e.preventDefault(); openModal(link.href); return; }
    bumpCount();
  }));
  confirm.addEventListener("click", () => {
    try { localStorage.setItem(SEEN_KEY, "1"); } catch (_) { /* private mode */ }
    bumpCount();
    closeModal();
  });

  /* ------------------------------------------------------------ waitlist */
  const form = $("#waitlist"), email = $("#wl-email"), msg = $("#wl-msg"), label = $("#wl-label");
  $$("[data-notify]").forEach(btn => btn.addEventListener("click", () => {
    label.textContent = `We'll email you once, the day Koovu for ${btn.dataset.notify} ships.`;
    form.scrollIntoView({ behavior: reduced ? "auto" : "smooth", block: "center" });
    email.focus({ preventScroll: true });
  }));
  const say = (text, tone) => { msg.textContent = text; msg.className = tone || ""; };
  form.addEventListener("submit", async e => {
    e.preventDefault();
    const address = email.value.trim().toLowerCase();
    if (!address) return;
    say("Adding you…");
    try {
      const res = await fetch(`${SB_URL}/rest/v1/waitlist`, {
        method: "POST", headers: { ...SB_HEADERS, Prefer: "return=minimal" }, body: JSON.stringify({ email: address }),
      });
      if (!res.ok) {
        const err = await res.json().catch(() => ({}));
        if (res.status === 409 || err.code === "23505") return say("You're already on the list.", "good");
        throw new Error("waitlist failed");
      }
      say("You're on the list. One email, the day it ships.", "good");
      form.reset();
    } catch (_) {
      say("That didn't go through. Check your connection and try again.", "bad");
    }
  });
})();
