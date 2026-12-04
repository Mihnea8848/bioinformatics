const TITLES = {
  1: "Nucleotide frequencies",
  2: "Translation",
  3: "Codon frequencies",
  4: "Genome reassembly",
  5: "Transposable elements",
  6: "Restriction digest and transposons",
  7: "Needleman-Wunsch alignment",
  8: "PWM genome scanner",
  9: "Markov chain log-likelihood",
};
const GENOME = "Laboratory 3/GCF_002194405.1_ViralProj390412_genomic.fna";

const nav = document.getElementById("nav");
const main = document.getElementById("main");
let labs = [];
let factory = null;
let frame = null;

function el(tag, attrs = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs)) {
    if (key === "class") node.className = value;
    else if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else node.setAttribute(key, value);
  }
  for (const child of children) node.append(child);
  return node;
}

function escape(text) {
  return text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
}

function inline(text) {
  const html = escape(text).replace(/`([^`]+)`/g, "<code>$1</code>");
  return /^[ACGTU]{30,}$/.test(text) ? `<span class="seq">${html}</span>` : html;
}

function markdown(source) {
  let html = "", para = [], stack = [];
  const closeLists = (depth) => {
    while (stack.length > depth) html += `</li></${stack.pop()}>`;
  };
  const flush = () => {
    if (para.length) html += `<p>${para.join("<br>")}</p>`;
    para = [];
    closeLists(0);
  };
  for (const raw of source.replace(/\r/g, "").split("\n")) {
    const line = raw.trimEnd();
    let m;
    if (/^#\s/.test(line)) {
      flush();
    } else if ((m = line.match(/^#{2,6}\s+(.*)/))) {
      flush();
      html += `<h3>${inline(m[1])}</h3>`;
    } else if ((m = line.match(/^(\s*)(?:([-*])|\d+\.)\s+(.*)/))) {
      if (para.length) flush();
      const depth = m[1].length >= 2 && stack.length ? 2 : 1;
      const kind = m[2] ? "ul" : "ol";
      closeLists(depth);
      if (stack.length === depth && stack[depth - 1] !== kind) closeLists(depth - 1);
      if (stack.length === depth) html += "</li>";
      else {
        stack.push(kind);
        html += `<${kind}>`;
      }
      html += `<li>${inline(m[3])}`;
    } else if (line === "") {
      flush();
    } else {
      if (stack.length) flush();
      para.push(inline(line.trim()));
    }
  }
  flush();
  return html;
}

async function getFactory() {
  if (factory) return factory;
  factory = new wasmoon.LuaFactory("vendor/wasmoon/glue.wasm");
  const genome = await (await fetch("labs/3/" + GENOME.split("/")[1])).arrayBuffer();
  await factory.mountFile("/" + GENOME, new Uint8Array(genome));
  for (const lab of labs) await factory.mountFile(`/Laboratory ${lab.n}/.keep`, "");
  return factory;
}

const PRELUDE = `
print = function(...)
    local t = table.pack(...)
    for i = 1, t.n do t[i] = tostring(t[i]) end
    __out(table.concat(t, "\\t") .. "\\n")
end
io.write = function(...)
    for _, v in ipairs({ ... }) do __out(tostring(v)) end
    return io.stdout
end
io.popen = function()
    local buffer = {}
    return {
        write = function(self, s) buffer[#buffer + 1] = s return self end,
        close = function() __plot(table.concat(buffer)) end,
    }
end
arg = { [0] = __script }
for i = 1, __argc do arg[i] = __argv(i - 1) end
`;

function splitArgs(text) {
  const args = [];
  const re = /"([^"]*)"|'([^']*)'|(\S+)/g;
  let m;
  while ((m = re.exec(text))) args.push(m[1] ?? m[2] ?? m[3]);
  return args;
}

function plot(script) {
  const title = (script.match(/set title '([^']*)'/) || [])[1] || "";
  const ylabel = (script.match(/set ylabel '([^']*)'/) || [])[1] || "";
  const data = [];
  let reading = false;
  for (const line of script.split("\n")) {
    if (line.startsWith("plot")) reading = true;
    else if (line.trim() === "e") reading = false;
    else if (reading && line.trim()) {
      const [key, value] = line.trim().split(/\s+/);
      data.push([key, Number(value)]);
    }
  }
  const ns = "http://www.w3.org/2000/svg";
  const left = 52, top = 30, h = 200, barW = data.length > 20 ? 16 : 34;
  const w = left + data.length * barW + 20;
  const rotate = data.length > 20;
  const bottom = rotate ? 46 : 30;
  const max = Math.max(...data.map((d) => d[1]), 1e-9);
  const step = [1, 2, 5, 10, 20, 25, 50].find((s) => max / s <= 6) || 100;
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("width", w);
  svg.setAttribute("height", top + h + bottom);
  const add = (tag, attrs, text) => {
    const node = document.createElementNS(ns, tag);
    for (const [k, v] of Object.entries(attrs)) node.setAttribute(k, v);
    if (text !== undefined) node.textContent = text;
    svg.append(node);
  };
  const top_ = Math.ceil(max / step) * step;
  const y = (v) => top + h - (v / top_) * h;
  add("text", { x: left, y: 16, "font-size": 13, "font-weight": "bold", fill: "#141414" }, title);
  for (let v = 0; v <= top_ + 1e-9; v += step) {
    add("line", { x1: left, x2: w - 10, y1: y(v), y2: y(v), stroke: "#e6e6e6" });
    add("text", { x: left - 6, y: y(v) + 4, "font-size": 11, "text-anchor": "end", fill: "#141414" }, v);
  }
  data.forEach(([key, value], i) => {
    const x = left + i * barW + barW * 0.15;
    add("rect", { x, y: y(value), width: barW * 0.7, height: top + h - y(value), fill: "#0072b2" });
    const cx = x + barW * 0.35, ly = top + h + 14;
    add("text", rotate
      ? { x: cx + 3, y: ly - 4, "font-size": 10, "text-anchor": "end", transform: `rotate(-90 ${cx + 3} ${ly - 4})`, fill: "#141414", "font-family": "Liberation Mono, monospace" }
      : { x: cx, y: ly, "font-size": 11, "text-anchor": "middle", fill: "#141414", "font-family": "Liberation Mono, monospace" }, key);
  });
  add("line", { x1: left, x2: left, y1: top, y2: top + h, stroke: "#141414" });
  add("line", { x1: left, x2: w - 10, y1: top + h, y2: top + h, stroke: "#141414" });
  add("text", { x: 12, y: top + h / 2, "font-size": 11, fill: "#777", "text-anchor": "middle", transform: `rotate(-90 12 ${top + h / 2})` }, ylabel);
  return svg;
}

async function run(lab, file, args, output) {
  output.replaceChildren();
  let pre = el("div");
  output.append(pre);
  const write = (text, cls) => {
    if (cls) pre.append(el("span", { class: cls }, text));
    else pre.append(text);
  };
  const f = await getFactory();
  const lua = await f.createEngine();
  lua.global.set("__out", (s) => write(s));
  lua.global.set("__plot", (s) => {
    output.append(plot(s));
    pre = el("div");
    output.append(pre);
  });
  lua.global.set("__script", `/Laboratory ${lab.n}/${file}`);
  lua.global.set("__argc", args.length);
  lua.global.set("__argv", (i) => args[i]);
  try {
    const source = await (await fetch(`labs/${lab.n}/${file}`)).text();
    await lua.doString(PRELUDE);
    await lua.doString(source);
  } catch (error) {
    write("\n" + String(error.message || error).replace(/\[string "[^"]*"\]/g, file), "error");
  } finally {
    lua.global.close();
  }
}

function terminal(lab) {
  const box = el("section");
  const tabs = el("div", { class: "tabs" });
  const body = el("div");
  box.append(tabs, body);
  const show = (file) => {
    for (const b of tabs.children) b.classList.toggle("active", b.textContent === file.replace(".lua", ""));
    const input = el("input", { type: "text", spellcheck: "false" });
    const output = el("div", { class: "output" });
    const source = el("pre", { class: "source", hidden: "" });
    const sourceButton = el("button", { class: "box", onclick: async () => {
      if (source.hidden && !source.textContent) source.textContent = await (await fetch(`labs/${lab.n}/${file}`)).text();
      source.hidden = !source.hidden;
      sourceButton.classList.toggle("on", !source.hidden);
    } }, "Source");
    const fasta = el("input", { type: "file", accept: ".fna,.fasta,.fa,.txt", onchange: async () => {
      const chosen = fasta.files[0];
      if (!chosen) return;
      const f = await getFactory();
      const path = "/upload/" + chosen.name.replace(/\s+/g, "_");
      await f.mountFile(path, new Uint8Array(await chosen.arrayBuffer()));
      input.value = path;
    } });
    const runButton = el("button", { class: "box", onclick: () => run(lab, file, splitArgs(input.value), output) }, "Run");
    body.replaceChildren(
      el("div", { class: "toolbar" }, runButton, el("label", {}, "arg"), input, el("label", {}, "FASTA"), fasta, sourceButton),
      source,
      output,
    );
    run(lab, file, [], output);
  };
  for (const file of lab.files) {
    tabs.append(el("button", { onclick: () => show(file) }, file.replace(".lua", "")));
  }
  show(lab.files[0]);
  return box;
}

function app(lab) {
  const iframe = el("iframe", { src: `play/${lab.n}/`, title: `Laboratory ${lab.n}`, allow: "fullscreen; clipboard-read; clipboard-write" });
  const holder = el("div", { class: "frame" }, iframe);
  const fit = () => {
    const scale = Math.min(1, holder.clientWidth / 1280);
    iframe.style.transform = `scale(${scale})`;
    holder.style.height = 820 * scale + "px";
  };
  frame = fit;
  requestAnimationFrame(fit);
  return el("section", {},
    el("div", { class: "toolbar", style: "margin-top: 18px" }, el("a", { class: "box", href: `play/${lab.n}/`, target: "_blank" }, "Full window")),
    holder,
  );
}

async function open(n) {
  const lab = labs.find((l) => l.n === n) || labs[0];
  for (const a of nav.children) a.classList.toggle("active", a.dataset.n === String(lab.n));
  frame = null;
  const notes = await (await fetch(`labs/${lab.n}/notes.md`)).text();
  main.replaceChildren(
    el("h2", {}, `Laboratory ${lab.n}`),
    el("p", { class: "subtitle" }, TITLES[lab.n] || ""),
  );
  const statement = el("div", { class: "statement" });
  statement.innerHTML = markdown(notes);
  main.append(statement, lab.app ? app(lab) : terminal(lab));
}

window.addEventListener("resize", () => frame && frame());
window.addEventListener("hashchange", () => open(Number(location.hash.replace("#lab-", ""))));

(async () => {
  labs = await (await fetch("labs.json")).json();
  for (const lab of labs) {
    nav.append(el("a", { href: `#lab-${lab.n}`, "data-n": lab.n }, el("span", { class: "num" }, String(lab.n)), TITLES[lab.n] || `Laboratory ${lab.n}`));
  }
  open(Number(location.hash.replace("#lab-", "")) || 1);
})();
