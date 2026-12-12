import { json, ok, fail } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Hub";
const done = () => [{ id: "s1", label: "Dizini bağla", href: "/settings/general", status: "completed", required: true }];
const open = () => [
  { id: "s1", label: "Dizini bağla", href: "/settings/general", status: "completed", required: true },
  { id: "s2", label: "Rolleri tanımla", href: "/settings/roles", status: "not-started", required: true },
  { id: "s3", label: "İlk daveti gönder", href: "/users?panel=create", status: "cannot-start", required: true },
];
export function server(state) {
  return async (route) => {
    const url = new URL(route.request().url());
    const path = url.pathname.replace(/^\/api/, "");
    state.calls.push(path);
    const d = state.delay ?? 0;
    const bad = () => json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), d);
    if (path === "/team/setup") return state.fail === "setup" ? bad() : json(route, 200, ok(state.firstRun ? open() : done()), state.setupDelay ?? d);
    if (path === "/team/attention") return state.fail === "attention" ? bad() : json(route, 200, ok(state.quiet ? { locked: 0, invited: 0, mine: 0 } : { locked: 3, invited: 7, mine: 2 }), state.attentionDelay ?? d);
    if (path === "/team/kpis") return state.fail === "kpis" ? bad() : json(route, 200, ok({ active: { value: "120", change: 0.02 }, created: { value: "6", change: -0.1 }, onTime: { value: "0.92", change: 0.01 } }), d);
    if (path === "/team/section-stats") return state.fail === "sections" ? bad() : json(route, 200, ok({ total: 140, active: 120, waiting: 2, reportsAt: "2026-11-03T09:00:00Z" }), d);
    if (path === "/audit/recent") return state.fail === "activity" ? bad() : json(route, 200, ok(state.quiet ? [] : [{ id: "a1", at: "2026-11-03T08:00:00Z", actor: "Örnek Yönetici", summary: "Kullanıcı 05 kilitlendi", href: "/users/usr_05?event=a1" }, { id: "a2", at: "2026-11-02T08:00:00Z", actor: "Örnek Yönetici", summary: "Kullanıcı 07 davet edildi", href: "/users/usr_07?event=a2" }]), d);
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
export const fresh = (o = {}) => ({ calls: [], ...o });

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh({ setupDelay: 1000 });
  await page.route(isApi, (route) => server(state)(route));

  await page.goto(`${BASE}/team`);
  await page.locator("h1", { hasText: "Ekip" }).waitFor();
  await sleep(500);
  R.check(NAME, "setup gate pending: real title, ghost below", (await page.locator("main .skeleton").count()) > 3);
  R.check(NAME, "gate pending: block queries already in flight", state.calls.includes("/team/attention") && state.calls.includes("/team/kpis"), state.calls.join());
  R.check(NAME, "gate pending: no header create", (await page.getByRole("link", { name: "Yeni kullanıcı" }).count()) === 0);
  await page.screenshot({ path: "e2e/shots/hub-skeleton.png", fullPage: true });
  await page.getByText("İlgi bekleyenler").waitFor();
  await page.getByText("Kullanıcı 05 kilitlendi").waitFor();
  const text = await page.locator("main").innerText();
  const order = ["İlgi bekleyenler", "Son 7 gün", "Bölümler", "Son hareketler"].map((w) => text.indexOf(w));
  R.check(NAME, "returning: four blocks in order", order.every((n, i) => n >= 0 && (i === 0 || order[i - 1] < n)), order.join());
  R.check(NAME, "attention: danger first, rows are links", (await page.locator('main a[href="/users?status=LOCKED"]').count()) === 1 && (await page.locator('main a[href="/users?status=LOCKED"]').innerText()).includes("kilitli"));
  R.check(NAME, "kpi: tiles link, figures formatted", (await page.locator('main a[href="/users?status=ACTIVE"]').innerText()).includes("120"));
  R.check(NAME, "sections: nav labels + status line", text.includes("120 aktif · 140 toplam") && text.includes("2 inceleme bekliyor"), text);
  R.check(NAME, "sections: overview is not a card", !text.includes("Genel bakış"));
  R.check(NAME, "header create appears", (await page.getByRole("link", { name: "Yeni kullanıcı" }).count()) === 1);
  R.check(NAME, "one h1", (await page.locator("h1").count()) === 1);
  await page.screenshot({ path: "e2e/shots/hub.png", fullPage: true });

  // block pending while others are in
  state = fresh({ attentionDelay: 1200 });
  await page.goto(`${BASE}/team`);
  await page.getByText("Kullanıcı 05 kilitlendi").waitFor();
  await sleep(300);
  R.check(NAME, "block pending: its own ghost", (await page.locator(".widget-card").first().locator(".skeleton").count()) > 0);

  // empty blocks keep their place
  state = fresh({ quiet: true });
  await page.goto(`${BASE}/team`);
  await page.getByText("Şu an bekleyen iş yok").waitFor();
  R.check(NAME, "empty: both blocks keep their place", (await page.locator("main").innerText()).includes("Henüz hareket yok"));
  await page.screenshot({ path: "e2e/shots/hub-empty.png", fullPage: true });

  // each block fails alone
  for (const [key, sentence] of [["attention", "Sayılar okunamadı."], ["activity", "Hareketler okunamadı."]]) {
    state = fresh({ fail: key });
    await page.goto(`${BASE}/team`);
    await page.getByText(sentence).waitFor();
    R.check(NAME, `block failed (${key}): the rest stands`, (await page.locator("main").innerText()).includes("Bölümler"));
    state.fail = undefined;
    await page.getByRole("button", { name: "Tekrar dene" }).first().click();
    await page.getByText(sentence).waitFor({ state: "detached" });
    R.check(NAME, `block retry recovers (${key})`, true);
  }
  state = fresh({ fail: "kpis" });
  await page.goto(`${BASE}/team`);
  await page.locator(".kpi").filter({ hasText: "Okunamadı" }).first().waitFor();
  R.check(NAME, "kpi failed: em dash and no link", (await page.locator('main a[href="/users?status=ACTIVE"]').count()) === 0 && (await page.locator(".kpi").first().innerText()).includes("—"));
  await page.screenshot({ path: "e2e/shots/hub-kpi-error.png", fullPage: true });

  // setup gate failed
  state = fresh({ fail: "setup" });
  await page.goto(`${BASE}/team`);
  await page.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  R.check(NAME, "gate failed: error under the real title", (await page.locator("h1").innerText()) === "Ekip");
  state.fail = undefined;
  await page.getByRole("button", { name: "Tekrar dene" }).click();
  await page.getByText("İlgi bekleyenler").waitFor();
  R.check(NAME, "gate retry recovers", true);

  // first run
  state = fresh({ firstRun: true });
  await page.goto(`${BASE}/team`);
  await page.getByText("Ekip kurulumu").waitFor();
  const t2 = await page.locator("main").innerText();
  R.check(NAME, "first run replaces the blocks", !t2.includes("İlgi bekleyenler") && t2.includes("Kurulum adımları"));
  R.check(NAME, "first run: next step is the one action", (await page.getByRole("link", { name: "Rolleri tanımla" }).count()) === 1 && (await page.locator('[aria-current="step"]').innerText()) === "Rolleri tanımla");
  R.check(NAME, "first run: cannot-start is plain text", (await page.getByRole("link", { name: "İlk daveti gönder" }).count()) === 0 && t2.includes("Henüz başlanamaz"));
  R.check(NAME, "first run: no header create", (await page.getByRole("link", { name: "Yeni kullanıcı" }).count()) === 0);
  await page.screenshot({ path: "e2e/shots/hub-first-run.png", fullPage: true });

  // role missing a section
  await page.addInitScript(() => { window.__LAB_DENIED__ = ["users.review", "users.create"]; });
  state = fresh();
  await page.goto(`${BASE}/team`);
  await page.getByText("İlgi bekleyenler").waitFor();
  await sleep(200);
  const t3 = await page.locator("main").innerText();
  R.check(NAME, "role missing a section: its row and card are gone", !t3.includes("İnceleme kuyruğu") && !t3.includes("inceleme sizi bekliyor"), t3);
  R.check(NAME, "role without create: no primary", (await page.getByRole("link", { name: "Yeni kullanıcı" }).count()) === 0);

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await ctx.close();

  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  let st = fresh();
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/team`);
  await p.getByText("Kullanıcı 05 kilitlendi").waitFor();
  await sleep(300);
  let o = await overflow(p);
  R.check(NAME, "375: no overflow, loaded", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/hub-375.png", fullPage: true });
  st = fresh({ firstRun: true });
  await p.goto(`${BASE}/team`);
  await p.getByText("Ekip kurulumu").waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, first run", noOverflow(o), JSON.stringify(o));
  st = fresh({ setupDelay: 1200 });
  await p.goto(`${BASE}/team`);
  await sleep(500);
  o = await overflow(p);
  R.check(NAME, "375: no overflow, skeleton", noOverflow(o), JSON.stringify(o));
  st = fresh({ fail: "setup" });
  await p.goto(`${BASE}/team`);
  await p.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, error", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
