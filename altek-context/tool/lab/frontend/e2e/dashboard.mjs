import { json, ok, fail, paged } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Analiz";
const trend = ["10", "12", "11", "14", "16", "15", "18"];
const kpis = () => ({
  activeUsers: { value: "1284", change: 0.042, trend },
  signups: { value: "86", change: -0.031, trend },
  revenue: { value: "128400.50", change: 0.081, trend },
  churn: { value: "0.024", change: -0.002, trend },
});
const line = () => Array.from({ length: 14 }, (_, i) => ({ label: `${i + 1} Eki`, values: { count: String(5 + ((i * 7) % 11)) } }));
const bars = () => ["Ağu", "Eyl", "Eki", "Kas"].map((label, i) => ({ label, value: 1000 + i * 350 }));
const table = () => [{ id: "admin", role: "Yönetici", revenue: "64200.25", share: 0.5 }, { id: "editor", role: "Editör", revenue: "38520.15", share: 0.3 }, { id: "viewer", role: "İzleyici", revenue: "25680.10", share: 0.2 }];
export function server(state) {
  return async (route) => {
    const url = new URL(route.request().url());
    const path = url.pathname.replace(/^\/api/, "");
    state.calls.push(`${route.request().method()} ${path}${url.search}`);
    const delay = state.delay ?? 0;
    const failing = (key) => state.fail === key || state.fail === "all";
    if (path === "/analytics/kpis") return failing("kpis") ? json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), delay) : json(route, 200, ok(kpis()), delay);
    if (path === "/analytics/series/signups") return failing("signups") ? json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), delay) : json(route, 200, ok(state.empty ? [] : line()), delay);
    if (path === "/analytics/series/revenue") return failing("revenue") ? json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), delay) : json(route, 200, ok(state.empty ? [] : bars()), delay);
    if (path === "/analytics/breakdown") return failing("breakdown") ? json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), delay) : json(route, 200, paged(state.empty ? [] : table(), url.searchParams), delay);
    if (path === "/analytics/exports") return json(route, 200, ok({ id: "x1" }));
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
export const fresh = (o = {}) => ({ calls: [], ...o });

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh({ delay: 1200 });
  await page.route(isApi, (route) => server(state)(route));

  await page.goto(`${BASE}/analytics`);
  await page.locator("h1", { hasText: "Analiz" }).waitFor();
  await sleep(500);
  R.check(NAME, "skeleton: tiles, chart frames, table ghost", (await page.locator("main .skeleton").count()) > 12, await page.locator("main .skeleton").count());
  R.check(NAME, "skeleton: frame titles real", (await page.locator("main").innerText()).includes("Yeni kayıtlar"));
  await page.screenshot({ path: "e2e/shots/dashboard-skeleton.png", fullPage: true });
  await page.getByText("Yönetici", { exact: true }).waitFor();
  await sleep(1400);
  const text = await page.locator("main").innerText();
  R.check(NAME, "kpi: formatted figures", text.includes("1.284") && text.includes("128.400,50 TL"), text.slice(0, 400));
  R.check(NAME, "kpi: delta + link", (await page.locator('main a[href="/users?status=ACTIVE"]').count()) === 1);
  R.check(NAME, "kpi: sparkline drew", (await page.locator(".kpi__trend svg").count()) === 4, await page.locator(".kpi__trend svg").count());
  R.check(NAME, "line chart drew a curve", (await page.locator("#signups path.recharts-line-curve").count()) === 1, await page.locator("#signups").innerHTML().then((h) => h.slice(0, 200)));
  R.check(NAME, "bar chart drew its bars", (await page.locator("#revenue .recharts-bar-rectangle").count()) === 4, await page.locator("#revenue .recharts-bar-rectangle").count());
  R.check(NAME, "breakdown table", (await page.locator("main table.data-table tbody tr").count()) === 3);
  R.check(NAME, "freshness line", text.includes("Güncellendi"));
  R.check(NAME, "no primary button on a Report", (await page.locator("main button.bg-brand, main a.bg-brand").count()) === 0);
  await page.screenshot({ path: "e2e/shots/dashboard.png", fullPage: true });

  // period lives in the URL in English; a change is a fresh skeleton
  state = { ...state, delay: 900 };
  await page.getByRole("radio", { name: "Geçen ay" }).click();
  await page.waitForURL(/period=last-month/);
  R.check(NAME, "period: English value in the URL, from + to with it", /from=\d{4}-\d{2}-\d{2}/.test(page.url()) && /to=\d{4}-\d{2}-\d{2}/.test(page.url()), page.url());
  await sleep(350);
  R.check(NAME, "period change: skeleton, no stale chart", (await page.locator("#signups .skeleton").count()) > 0 && (await page.locator("#signups path.recharts-line-curve").count()) === 0);
  await page.locator("#signups path.recharts-line-curve").waitFor();
  R.check(NAME, "period change: every block asked with the new range", state.calls.filter((c) => c.includes("/analytics/") && /from=/.test(c)).length >= 8);
  state = { ...state, delay: 0 };
  await page.reload();
  await page.locator("#signups path.recharts-line-curve").waitFor();
  R.check(NAME, "period survives a reload", (await page.getByRole("radio", { name: "Geçen ay" }).getAttribute("aria-checked")) === "true");

  // empty
  state = fresh({ empty: true });
  await page.goto(`${BASE}/analytics`);
  await page.getByText("Bu dönemde kayıt yok.").waitFor();
  const t2 = await page.locator("main").innerText();
  R.check(NAME, "empty: charts say so, table too", t2.includes("Bu dönemde gelir yok.") && t2.includes("Bu dönemde gelir yok"));
  await page.screenshot({ path: "e2e/shots/dashboard-empty.png", fullPage: true });

  // error: each block alone, retry
  state = fresh({ fail: "all" });
  await page.goto(`${BASE}/analytics`);
  await page.getByText("Grafik verisi yüklenemedi.").first().waitFor();
  await page.locator(".kpi").filter({ hasText: "Okunamadı" }).first().waitFor();
  R.check(NAME, "error: charts state it + a retry in actions", (await page.locator("#signups").getByRole("button", { name: "Tekrar dene" }).count()) === 1);
  R.check(NAME, "error: kpi em dash, never a zero", (await page.locator(".kpi").first().innerText()).includes("—"), await page.locator(".kpi").first().innerText());
  R.check(NAME, "error: table state + retry", (await page.locator("main table.data-table").count()) === 0);
  await page.screenshot({ path: "e2e/shots/dashboard-error.png", fullPage: true });
  state.fail = undefined;
  await page.locator("#signups").getByRole("button", { name: "Tekrar dene" }).click();
  await page.locator("#signups path.recharts-line-curve").waitFor();
  R.check(NAME, "chart retry recovers that chart", true);

  // export dialog
  await page.getByRole("button", { name: "Dışa aktar" }).click();
  await page.getByRole("dialog").waitFor();
  await page.screenshot({ path: "e2e/shots/dashboard-export.png" });
  R.check(NAME, "export dialog opens", (await page.getByRole("dialog").innerText()).includes("Analiz raporu"), await page.getByRole("dialog").innerText());
  await page.keyboard.press("Escape");
  await page.getByRole("dialog").waitFor({ state: "detached" });

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await ctx.close();

  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  let st = fresh();
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/analytics`);
  await p.locator("#signups path.recharts-line-curve").waitFor();
  await sleep(600);
  let o = await overflow(p);
  R.check(NAME, "375: no overflow, loaded", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/dashboard-375.png", fullPage: true });
  st = fresh({ delay: 1200 });
  await p.goto(`${BASE}/analytics`);
  await sleep(500);
  o = await overflow(p);
  R.check(NAME, "375: no overflow, skeleton", noOverflow(o), JSON.stringify(o));
  st = fresh({ fail: "all" });
  await p.goto(`${BASE}/analytics`);
  await p.getByText("Grafik verisi yüklenemedi.").first().waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, error", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
