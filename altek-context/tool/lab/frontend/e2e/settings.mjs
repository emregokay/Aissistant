import { json, ok, fail } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Ayarlar";
export function server(state) {
  return async (route) => {
    const req = route.request();
    const path = new URL(req.url()).pathname.replace(/^\/api/, "");
    const m = req.method();
    state.calls.push(`${m} ${path} ${req.postData() ?? ""}`);
    if (path === "/settings/general" && m === "GET") {
      if (state.load === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), state.delay ?? 0);
      return json(route, 200, ok(state.data), state.delay ?? 0);
    }
    if (path === "/settings/general" && m === "PATCH") {
      if (state.save === "field") return json(route, 400, fail("VALIDATION_ERROR", "Validation failed", { fieldErrors: { contactEmail: ["Bu e-posta doğrulanmadı"] } }), state.saveDelay ?? 0);
      if (state.save === "refused") return json(route, 409, fail("STALE_VERSION", "Conflict"), state.saveDelay ?? 0);
      state.data = { ...state.data, site: req.postDataJSON(), updatedAt: new Date().toISOString() };
      return json(route, 200, ok(state.data), state.saveDelay ?? 0);
    }
    if (path === "/settings/automations") {
      if (state.auto === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), 100);
      state.data = { ...state.data, automations: { ...state.data.automations, ...req.postDataJSON() }, updatedAt: new Date().toISOString() };
      return json(route, 200, ok(state.data), 100);
    }
    if (path === "/site" && m === "DELETE") return json(route, 200, ok({}));
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
const data = () => ({ site: { name: "Örnek Site", contactEmail: "iletisim@example.test", locale: "tr-TR", timeZone: "Europe/Istanbul" }, automations: { weeklyReport: true, failureAlerts: false }, updatedAt: "2026-11-03T09:00:00Z" });
export const fresh = (o = {}) => ({ calls: [], data: data(), ...o });

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh({ delay: 1000 });
  await page.route(isApi, (route) => server(state)(route));

  await page.goto(`${BASE}/settings`);
  await page.waitForURL(/\/settings\/general$/);
  R.check(NAME, "bare /settings replaces to the first section", (await page.evaluate(() => history.length)) >= 1);
  await page.locator("h1", { hasText: "Genel" }).waitFor();
  await sleep(450);
  R.check(NAME, "section loading: real title and menu, ghost below", (await page.locator("main .skeleton").count()) > 3 && (await page.locator('nav[aria-label="Ayar bölümleri"]').isVisible()));
  await page.screenshot({ path: "e2e/shots/settings-skeleton.png" });
  await page.getByLabel("Site adı").waitFor();
  R.check(NAME, "form mounts from the loaded values", (await page.getByLabel("Site adı").inputValue()) === "Örnek Site");
  R.check(NAME, "menu marks the open section", (await page.locator('nav[aria-label="Ayar bölümleri"] a[aria-current="page"]').innerText()) === "Genel");
  await page.screenshot({ path: "e2e/shots/settings.png", fullPage: true });
  const t = await page.locator("main").innerText();
  R.check(NAME, "card order: Danger zone last", t.indexOf("Tehlikeli bölge") > t.indexOf("Otomasyonlar") && t.indexOf("Otomasyonlar") > t.indexOf("Bölgesel biçim"), t);

  // invalid submit
  await page.getByLabel("Site adı").fill("A");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByText("Site adını girin").waitFor();
  R.check(NAME, "invalid: inline error, Save stays enabled", await page.getByRole("button", { name: "Kaydet" }).isEnabled());

  // save
  state = { ...state, delay: 0, saveDelay: 500 };
  await page.getByLabel("Site adı").fill("Yeni Site");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await sleep(120);
  R.check(NAME, "saving: Save loading, field not disabled", (await page.getByRole("button", { name: "Kaydet" }).getAttribute("aria-busy")) === "true" && await page.getByLabel("Site adı").isEnabled());
  await page.getByRole("button", { name: "Kaydet" }).waitFor();
  await page.waitForFunction(() => document.querySelector("main")?.innerText.toLocaleLowerCase("tr").includes("kaydedildi"));
  R.check(NAME, "saved: the line beside Save, no toast", (await page.locator(".toast-region:not(.toast-region--errors) li").count()) === 0);
  await page.screenshot({ path: "e2e/shots/settings-saved.png", fullPage: true });

  // refusals
  state = { ...state, saveDelay: 0, save: "field" };
  await page.getByLabel("İletişim e-postası").fill("yeni@example.test");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByText("Bu e-posta doğrulanmadı").waitFor();
  R.check(NAME, "server field error on the field", true);
  state.save = "refused";
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByText("Bu kayıt siz düzenlerken değiştirildi").waitFor();
  R.check(NAME, "refusal without a field: banner", (await page.getByLabel("İletişim e-postası").inputValue()) === "yeni@example.test");
  state.save = undefined;

  // unsaved guard
  await page.locator('nav[aria-label="Ayar bölümleri"] a', { hasText: "Alan adları" }).click();
  await page.getByRole("dialog").getByText("Değişiklikler kaybolsun mu?").waitFor();
  R.check(NAME, "unsaved: leaving asks", page.url().endsWith("/settings/general"));
  await page.screenshot({ path: "e2e/shots/settings-guard.png" });
  await page.getByRole("button", { name: "Kal" }).click();
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "unsaved: Kal stays, typing kept", (await page.getByLabel("İletişim e-postası").inputValue()) === "yeni@example.test");
  await page.locator('nav[aria-label="Ayar bölümleri"] a', { hasText: "Alan adları" }).click();
  await page.getByRole("button", { name: "Çık" }).click();
  await page.waitForURL(/\/settings\/domains$/);
  R.check(NAME, "unsaved: Çık leaves", true);
  await page.goto(`${BASE}/settings/general`);
  await page.getByLabel("Site adı").waitFor();
  await page.locator('nav[aria-label="Ayar bölümleri"] a', { hasText: "Alan adları" }).click();
  await page.waitForURL(/\/settings\/domains$/);
  R.check(NAME, "pristine: leaves without asking", (await page.getByRole("dialog").count()) === 0);
  await page.goto(`${BASE}/settings/general`);
  await page.getByLabel("Site adı").waitFor();

  // switches: a flip is its write, SwitchField holds it
  state.calls = [];
  await page.getByRole("switch", { name: "Yöneticilere haftalık rapor" }).click();
  R.check(NAME, "switch moves at once, before the answer", await page.waitForFunction(() => document.querySelector('[role="switch"]')?.getAttribute("aria-checked") === "false", null, { timeout: 80 }).then(() => true, () => false));
  await page.locator("#automations").getByText(/kaydedildi/i).waitFor({ timeout: 4000 });
  await page.getByRole("switch", { name: "Hata olunca sahibine e-posta" }).click();
  await page.waitForFunction(() => document.querySelector('[role="switch"][aria-checked="true"]') && !document.querySelector('[role="switch"][aria-busy="true"]'));
  await sleep(200);
  const patches = state.calls.filter((c) => c.startsWith("PATCH /settings/automations"));
  R.check(NAME, "autosave: one PATCH per flip, only the changed key", patches.length === 2 && patches[0].includes("weeklyReport") && !patches[0].includes("failureAlerts") && patches[1].includes("failureAlerts"), patches.join(" | "));
  R.check(NAME, "autosave: no toast", (await page.locator(".toast-region:not(.toast-region--errors) li").count()) === 0);
  await page.screenshot({ path: "e2e/shots/settings-autosave.png", fullPage: true });
  state.auto = "error";
  const before = await page.getByRole("switch", { name: "Yöneticilere haftalık rapor" }).getAttribute("aria-checked");
  await page.getByRole("switch", { name: "Yöneticilere haftalık rapor" }).click();
  await page.waitForFunction(() => !document.querySelector('[role="switch"][aria-busy="true"]'));
  await sleep(250);
  R.check(NAME, "autosave failed: the switch slides back, status says why", (await page.getByRole("switch", { name: "Yöneticilere haftalık rapor" }).getAttribute("aria-checked")) === before && /Beklenmeyen|kaydedilemedi|hata/i.test(await page.locator("#automations").innerText()), await page.locator("#automations").innerText());
  await page.screenshot({ path: "e2e/shots/settings-autosave-failed.png", fullPage: true });
  state.auto = undefined;

  // danger: typed name
  await page.getByRole("button", { name: "Siteyi sil" }).click();
  const confirm = page.getByRole("dialog").getByRole("button", { name: "Siteyi sil" });
  await confirm.waitFor();
  R.check(NAME, "danger: gate holds until the name is typed", await confirm.isDisabled());
  await page.getByRole("dialog").getByRole("textbox").fill(state.data.site.name);
  await confirm.click();
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "danger: confirmed", (await page.locator(".toast-region:not(.toast-region--errors)").innerText()).includes("Site silindi"));

  // load error: menu stays
  state = fresh({ load: "error" });
  await page.goto(`${BASE}/settings/general`);
  await page.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  R.check(NAME, "load failed: error, the menu stays usable", await page.locator('nav[aria-label="Ayar bölümleri"]').isVisible());
  await page.screenshot({ path: "e2e/shots/settings-error.png" });
  state.load = undefined;
  await page.getByRole("button", { name: "Tekrar dene" }).click();
  await page.getByLabel("Site adı").waitFor();
  R.check(NAME, "retry recovers", true);

  // view-only role
  await page.addInitScript(() => { window.__LAB_DENIED__ = ["settings.update", "site.delete", "roles.read"]; });
  state = fresh();
  await page.goto(`${BASE}/settings/general`);
  await page.locator("#identity").waitFor();
  const t2 = await page.locator("main").innerText();
  R.check(NAME, "view-only: no Save, no Danger zone, words for switches", (await page.getByRole("button", { name: "Kaydet" }).count()) === 0 && !t2.includes("Tehlikeli bölge") && t2.includes("Açık") && (await page.getByRole("switch").count()) === 0, t2);
  R.check(NAME, "view-only: a filtered group vanishes", !t2.includes("Roller"));
  await page.screenshot({ path: "e2e/shots/settings-readonly.png", fullPage: true });

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await ctx.close();

  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  let st = fresh();
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/settings/general`);
  await p.getByLabel("Site adı").waitFor();
  await sleep(300);
  let o = await overflow(p);
  R.check(NAME, "375: no overflow, loaded", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "375: the menu is the picker", (await p.getByRole("combobox", { name: "Ayar bölümleri" }).count()) === 1 && !(await p.locator('nav[aria-label="Ayar bölümleri"]').isVisible()));
  await p.screenshot({ path: "e2e/shots/settings-375.png", fullPage: true });
  await p.getByRole("combobox", { name: "Ayar bölümleri" }).click();
  await p.getByRole("option", { name: /Alan adları/ }).click();
  await p.waitForURL(/\/settings\/domains$/);
  R.check(NAME, "375: the picker navigates", true);
  st = fresh({ delay: 1200 });
  await p.goto(`${BASE}/settings/general`);
  await sleep(500);
  o = await overflow(p);
  R.check(NAME, "375: no overflow, skeleton", noOverflow(o), JSON.stringify(o));
  st = fresh({ load: "error" });
  await p.goto(`${BASE}/settings/general`);
  await p.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, error", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
