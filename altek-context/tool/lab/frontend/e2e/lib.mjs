export { chromium } from "playwright";
// A predicate and not a glob: a glob on api also catches the module /src/lib/api/client.ts.
export const isApi = (url) => url.pathname.startsWith("/api/");
export const BASE = process.env.LAB_BASE ?? "http://localhost:3199";

export function report() {
  const rows = [];
  return {
    rows,
    check(page, state, pass, detail = "") {
      rows.push({ page, state, pass: Boolean(pass), detail: pass ? "" : String(detail) });
      console.log(`${pass ? "ok  " : "FAIL"} ${page} | ${state}${pass ? "" : " :: " + detail}`);
      return Boolean(pass);
    },
    print() {
      const failed = rows.filter((r) => !r.pass);
      console.log(`\n${rows.length} checks, ${failed.length} failed`);
      for (const r of failed) console.log(`FAIL ${r.page} | ${r.state} :: ${r.detail}`);
      return failed.length;
    },
  };
}

/** Everything the console said that a page must not say. A failed request's own line is the browser's, and expected. */
export function watch(page, bag) {
  page.on("console", (m) => {
    const t = m.text();
    if (m.type() !== "error" && m.type() !== "warning") return;
    if (t.startsWith("Failed to load resource")) return;
    bag.push(`${m.type()}: ${t.slice(0, 400)}`);
  });
  page.on("pageerror", (e) => bag.push(`pageerror: ${String(e).slice(0, 400)}`));
}

export async function overflow(page) {
  return page.evaluate(() => {
    const doc = document.documentElement;
    const main = document.querySelector("main");
    const wide = [];
    const limit = window.innerWidth + 1;
    if (main) {
      for (const el of main.querySelectorAll("*")) {
        const r = el.getBoundingClientRect();
        if (r.width > 0 && r.right > limit && getComputedStyle(el).position !== "fixed") {
          let clipped = false;
          for (let p = el.parentElement; p && p !== main; p = p.parentElement) {
            const o = getComputedStyle(p).overflowX;
            if (o === "auto" || o === "scroll" || o === "hidden" || o === "clip") { clipped = true; break; }
          }
          if (!clipped) wide.push(`${el.tagName.toLowerCase()}.${String(el.className).slice(0, 60)} right=${Math.round(r.right)}`);
        }
      }
    }
    return { doc: doc.scrollWidth, win: window.innerWidth, main: main?.scrollWidth ?? 0, mainClient: main?.clientWidth ?? 0, wide: wide.slice(0, 5) };
  });
}
export const noOverflow = (o) => o.doc <= o.win && o.main <= o.mainClient && o.wide.length === 0;
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
