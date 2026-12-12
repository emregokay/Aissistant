import { json, ok, fail, paged, makeUsers } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Kayıt";
const tasksOf = (n) => Array.from({ length: n }, (_, i) => ({ id: `t${i + 1}`, title: `Görev ${i + 1}`, dueOn: `2026-11-${String(10 + (i % 18)).padStart(2, "0")}` }));
const audit = () => [
  { id: "a1", at: "2026-11-01T09:12:00+03:00", actor: { displayName: "Örnek Yönetici" }, action: "UPDATE", entity: "Kullanıcı", summary: "Rol değişti", changes: [{ label: "Rol", before: "İzleyici", after: "Editör" }] },
  { id: "a2", at: "2026-10-31T10:00:00+03:00", actor: { displayName: "Örnek Yönetici" }, action: "CREATE", entity: "Kullanıcı", summary: "Hesap açıldı" },
];
export function server(state) {
  return async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const path = url.pathname.replace(/^\/api/, "");
    const m = req.method();
    state.calls.push(`${m} ${path}${url.search}`);
    if (path === "/tasks") {
      if (state.tasks === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"));
      return json(route, 200, paged(tasksOf(state.taskCount), url.searchParams), state.taskDelay ?? 0);
    }
    if (path === "/audit") {
      if (state.audit === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"));
      return json(route, 200, paged(state.audit === "empty" ? [] : audit(), url.searchParams));
    }
    if (path === "/users" && m === "GET") return json(route, 200, paged(state.users, url.searchParams));
    let one = path.match(/^\/users\/(usr_\w+)\/(unlock|sync)$/);
    if (one) {
      const u = state.users.find((x) => x.id === one[1]);
      if (one[2] === "unlock") u.status = "ACTIVE";
      return json(route, 200, ok(u));
    }
    one = path.match(/^\/users\/(usr_\w+)$/);
    if (one) {
      const u = state.users.find((x) => x.id === one[1]);
      if (m === "GET") {
        if (state.record === "error") return json(route, 404, fail("NOT_FOUND", "Kullanıcı bulunamadı"), state.delay ?? 0);
        return json(route, 200, ok(u), state.delay ?? 0);
      }
      if (m === "PATCH") { Object.assign(u, req.postDataJSON()); return json(route, 200, ok(u)); }
      if (m === "DELETE") { state.users = state.users.filter((x) => x !== u); return json(route, 200, ok({})); }
    }
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
export const fresh = (o = {}) => ({ users: makeUsers(12), calls: [], taskCount: 3, ...o });

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh({ delay: 800, taskDelay: 3500 });
  await page.route(isApi, (route) => server(state)(route));

  await page.goto(`${BASE}/users/usr_01`);
  await sleep(500);
  R.check(NAME, "skeleton: header ghost while the record loads", (await page.locator("main h1").count()) === 0 && (await page.locator("main .skeleton").count()) > 3, await page.locator("main").innerText());
  R.check(NAME, "skeleton: card headings real at t=0", (await page.locator("main").innerText()).includes("Bilgiler") && (await page.locator("main").innerText()).includes("Görevler"));
  await page.screenshot({ path: "e2e/shots/record-skeleton.png" });
  await page.locator("main h1").waitFor();
  R.check(NAME, "record: h1 is the record", (await page.locator("main h1").innerText()) === "Kullanıcı 01");
  await sleep(350);
  R.check(NAME, "section pending keeps its own ghost", (await page.locator("#tasks .skeleton").count()) > 0, await page.locator("#tasks").innerText());
  await page.getByRole("link", { name: "Görev 1", exact: true }).waitFor();
  const text = await page.locator("main").innerText();
  R.check(NAME, "record: facts + sections rendered", ["Durum", "Rol", "Son düzenleyen", "Güncellendi", "E-posta", "Hareketler", "Eşitleme", "Tehlikeli bölge"].every((w) => text.includes(w)), text);
  R.check(NAME, "activity: AuditTrail rows", text.includes("Rol değişti"));
  R.check(NAME, "one primary: Düzenle", (await page.getByRole("link", { name: "Düzenle" }).count()) === 1);
  R.check(NAME, "h1 count = 1", (await page.locator("h1").count()) === 1);
  await page.screenshot({ path: "e2e/shots/record.png", fullPage: true });

  // outline
  await page.locator('nav[aria-label="Bu sayfada"] a', { hasText: "Tehlikeli bölge" }).click();
  await sleep(350);
  R.check(NAME, "outline: jump scrolls the section into view", await page.evaluate(() => { const r = document.getElementById("danger").getBoundingClientRect(); return r.top < innerHeight && r.bottom > 0; }));
  R.check(NAME, "outline: aria-current=location", (await page.locator('nav[aria-label="Bu sayfada"] a[aria-current="location"]').count()) === 1);

  // fold closed by default, opens on press
  await page.goto(`${BASE}/users/usr_01`);
  await page.getByRole("link", { name: "Görev 1", exact: true }).waitFor();
  const fold = page.getByRole("button", { name: /Kaynak bilgileri \(2\)/ });
  R.check(NAME, "fold: closed by default", (await fold.getAttribute("aria-expanded")) === "false");
  await fold.click();
  await sleep(450);
  R.check(NAME, "fold: opens, shows set fields", (await page.locator("#sync").innerText()).includes("Dizin aktarımı"), await page.locator("#sync").innerText());

  // sync failed: first card, open, retry
  state = fresh();
  await page.goto(`${BASE}/users/usr_03`);
  await page.getByRole("button", { name: "Yeniden eşitle" }).waitFor();
  const firstSection = await page.locator("main section h2").first().innerText();
  R.check(NAME, "sync failed: its card moves first, fold open", firstSection.includes("Eşitleme"), firstSection);
  await page.screenshot({ path: "e2e/shots/record-sync-failed.png" });
  await page.getByRole("button", { name: "Yeniden eşitle" }).click();
  await page.locator(".toast-region:not(.toast-region--errors)").getByText("Eşitleme başladı").waitFor();
  R.check(NAME, "sync retry toasts", true);

  // locked: primary step
  await page.goto(`${BASE}/users/usr_05`);
  await page.getByRole("button", { name: "Kilidi aç" }).waitFor();
  R.check(NAME, "locked: primary is the step, edit is secondary", (await page.getByRole("link", { name: "Düzenle" }).count()) === 1);
  await page.getByRole("button", { name: "Kilidi aç" }).click();
  await page.getByRole("button", { name: "Kilidi aç" }).waitFor({ state: "detached" });
  R.check(NAME, "unlock swaps the primary back", true);

  // no tasks, > 10 tasks
  state = fresh({ taskCount: 0 });
  await page.goto(`${BASE}/users/usr_01`);
  await page.getByText("Bağlı görev yok").waitFor();
  R.check(NAME, "no related rows: no-data in the card", (await page.getByRole("link", { name: "Görev ekle" }).count()) === 1);
  state = fresh({ taskCount: 12 });
  await page.goto(`${BASE}/users/usr_01`);
  await page.getByRole("link", { name: "Tümünü gör (12)" }).waitFor();
  R.check(NAME, "> 10 related: 5 rows and a counted link", (await page.locator("#tasks tbody tr").count()) === 5);

  // section failed
  state = fresh({ tasks: "error" });
  await page.goto(`${BASE}/users/usr_01`);
  await page.locator("#tasks").getByRole("alert").waitFor();
  R.check(NAME, "section failed: error in that card only", (await page.locator("main h1").innerText()) === "Kullanıcı 01" && (await page.locator("#details").innerText()).includes("E-posta"));
  R.check(NAME, "outline marks the failed section", (await page.locator('nav[aria-label="Bu sayfada"] a', { hasText: "Görevler" }).innerText()).includes("Hata"));
  await page.screenshot({ path: "e2e/shots/record-section-error.png" });
  state.tasks = "ok";
  await page.locator("#tasks").getByRole("button", { name: "Tekrar dene" }).click();
  await page.getByRole("link", { name: "Görev 1", exact: true }).waitFor();
  R.check(NAME, "section retry recovers", true);
  // audit failed + empty
  state = fresh({ audit: "error" });
  await page.goto(`${BASE}/users/usr_01`);
  await page.locator("#activity").getByRole("alert").waitFor();
  R.check(NAME, "activity failed: retry", (await page.locator("#activity").getByRole("button", { name: "Tekrar dene" }).count()) === 1);
  state = fresh({ audit: "empty" });
  await page.goto(`${BASE}/users/usr_01`);
  await page.getByRole("link", { name: "Görev 1", exact: true }).waitFor();
  await sleep(300);
  R.check(NAME, "activity empty: the trail says so", (await page.locator("#activity").innerText()).length > 12, await page.locator("#activity").innerText());

  // full-page error, URL kept
  state = fresh({ record: "error" });
  await page.goto(`${BASE}/users/usr_01`);
  await page.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  R.check(NAME, "record failed: full-page error, URL kept", (await page.locator("h1").innerText()) === "Bu kullanıcı açılamadı" && page.url().endsWith("/users/usr_01"));
  await page.screenshot({ path: "e2e/shots/record-error.png" });
  state.record = undefined;
  await page.getByRole("button", { name: "Tekrar dene" }).click();
  await page.locator("h1", { hasText: "Kullanıcı 01" }).waitFor();
  R.check(NAME, "record retry recovers", true);

  // edit in the drawer patches the record
  await page.getByRole("link", { name: "Düzenle" }).click();
  await page.waitForURL(/panel=edit&id=usr_01/);
  await page.getByLabel("Ad soyad").waitFor();
  await page.getByLabel("Ad soyad").fill("Yeni Ad");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByRole("dialog").waitFor({ state: "detached" });
  await page.locator("h1", { hasText: "Yeni Ad" }).waitFor();
  R.check(NAME, "drawer save closes and patches the record", !page.url().includes("panel"));

  // Danger zone: typed confirm, leave with replace
  await page.getByRole("button", { name: "Kullanıcıyı sil" }).click();
  await page.getByRole("dialog").waitFor();
  const confirm = page.getByRole("dialog").getByRole("button", { name: "Kullanıcıyı sil" });
  R.check(NAME, "danger: confirm disabled until the name is typed", await confirm.isDisabled());
  await page.screenshot({ path: "e2e/shots/record-danger.png" });
  await page.getByRole("dialog").getByRole("textbox").fill("Yeni Ad");
  R.check(NAME, "danger: typed name enables it", await confirm.isEnabled());
  await confirm.click();
  await page.waitForURL(/\/users$/);
  R.check(NAME, "danger: leaves for the list", true);
  await page.locator(".toast-region:not(.toast-region--errors)").getByText("Yeni Ad silindi").waitFor();
  R.check(NAME, "danger: toast on the list", true);

  // no permission: Danger zone absent
  await page.addInitScript(() => { window.__LAB_DENIED__ = ["users.delete"]; });
  state = fresh();
  await page.goto(`${BASE}/users/usr_01`);
  await page.locator("h1", { hasText: "Kullanıcı 01" }).waitFor();
  await sleep(100);
  R.check(NAME, "role without delete: the Danger zone is absent", (await page.locator("#danger").count()) === 0);

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await ctx.close();

  // phone
  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  let st = fresh({ taskCount: 12 });
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/users/usr_03`);
  await p.getByRole("button", { name: "Yeniden eşitle" }).waitFor();
  await p.getByRole("link", { name: "Görev 1", exact: true }).waitFor();
  await sleep(300);
  let o = await overflow(p);
  R.check(NAME, "375: no overflow, loaded", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/record-375.png", fullPage: true });
  R.check(NAME, "375: outline is the picker", (await p.getByRole("combobox", { name: "Bu sayfada" }).count()) === 1 && !(await p.locator('nav[aria-label="Bu sayfada"]').isVisible()));
  st = fresh({ delay: 1200 });
  await p.goto(`${BASE}/users/usr_01`);
  await sleep(500);
  o = await overflow(p);
  R.check(NAME, "375: no overflow, skeleton", noOverflow(o), JSON.stringify(o));
  st = fresh({ record: "error" });
  await p.goto(`${BASE}/users/usr_01`);
  await p.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, error", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
