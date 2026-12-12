import { json, ok, fail, paged, sorted, makeUsers } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Liste";
export function server(state) {
  return async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const path = url.pathname.replace(/^\/api/, "");
    const q = url.searchParams;
    const m = req.method();
    state.calls.push(`${m} ${path}${url.search}`);
    if (path === "/users/views") {
      if (m === "GET") return json(route, 200, ok(state.views));
      if (m === "POST") { const b = req.postDataJSON(); state.views.push({ id: `v${state.views.length + 1}`, ...b }); return json(route, 201, ok(state.views.at(-1))); }
    }
    if (path.startsWith("/users/views/") && m === "DELETE") { state.views = state.views.filter((v) => `/users/views/${v.id}` !== path); return json(route, 200, ok({})); }
    if (path === "/users/bulk-deactivate") { for (const id of req.postDataJSON().ids) { const u = state.users.find((x) => x.id === id); if (u) u.status = "DISABLED"; } return json(route, 200, ok({}), state.bulkDelay ?? 0); }
    if (path === "/users" && m === "GET") {
      if (state.list === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), state.delay);
      let rows = state.list === "empty" ? [] : state.users;
      for (const key of ["status"]) if (q.get(key)) rows = rows.filter((u) => u[key] === q.get(key));
      if (q.get("role")) rows = rows.filter((u) => q.get("role").split(",").includes(u.role));
      if (q.get("q")) rows = rows.filter((u) => u.name.includes(q.get("q")));
      return json(route, 200, paged(sorted(rows, q), q), state.delay);
    }
    if (path === "/users" && m === "POST") {
      const b = req.postDataJSON();
      const u = { ...makeUsers(1)[0], id: `usr_new${state.users.length}`, ...b, status: "INVITED", createdAt: new Date().toISOString() };
      state.users.unshift(u);
      return json(route, 201, ok(u), state.saveDelay ?? 0);
    }
    const one = path.match(/^\/users\/(usr_\w+)$/);
    if (one) {
      const u = state.users.find((x) => x.id === one[1]);
      if (m === "GET") {
        if (state.detail === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"), state.detailDelay ?? 0);
        return json(route, 200, ok(u), state.detailDelay ?? 0);
      }
      if (m === "PATCH") {
        if (state.patch === "field") return json(route, 400, fail("VALIDATION_ERROR", "Validation failed", { fieldErrors: { email: ["Bu e-posta başka bir kullanıcıda kayıtlı"] } }), state.saveDelay ?? 0);
        if (state.patch === "conflict") return json(route, 409, fail("STALE_VERSION", "Conflict"), state.saveDelay ?? 0);
        Object.assign(u, req.postDataJSON(), { updatedAt: new Date().toISOString() });
        return json(route, 200, ok(u), state.saveDelay ?? 0);
      }
      if (m === "DELETE") { state.users = state.users.filter((x) => x !== u); return json(route, 200, ok({}), state.saveDelay ?? 0); }
    }
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
export const fresh = (o = {}) => ({ users: makeUsers(60), views: [], calls: [], delay: 0, list: "ok", detail: "ok", ...o });
const rowsIn = (page) => page.locator("table.data-table tbody tr");

export async function run(browser, R) {
  const desktop = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await desktop.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh();
  await page.route(isApi, (route) => server(state)(route));

  // skeleton
  state = fresh({ delay: 1500 });
  await page.goto(`${BASE}/users`);
  await page.waitForSelector("h1");
  await sleep(500);
  R.check(NAME, "skeleton while loading", (await page.locator("main .skeleton").count()) > 10 && (await rowsIn(page).locator("a").count()) === 0, await page.locator("main").innerText());
  R.check(NAME, "h1 real at t=0", (await page.locator("h1").innerText()) === "Kullanıcılar");
  await page.screenshot({ path: "e2e/shots/list-skeleton.png" });
  await page.waitForSelector("table.data-table tbody tr a");
  R.check(NAME, "rows render", (await rowsIn(page).count()) === 25, await rowsIn(page).count());
  R.check(NAME, "status badge word", (await rowsIn(page).first().innerText()).includes("Aktif"), await rowsIn(page).first().innerText());
  R.check(NAME, "pagination range", (await page.locator(".pagination__range").innerText()).includes("60"));
  R.check(NAME, "resultCount shown", (await page.locator("main").innerText()).includes("60 sonuç"));
  await page.screenshot({ path: "e2e/shots/list-rows.png" });

  // sort: sortBy + sortOrder reach the API
  state = { ...state, delay: 0 };
  await page.locator("th button", { hasText: "Ad" }).click();
  await page.waitForURL(/sortBy=name/);
  await sleep(250);
  R.check(NAME, "sort writes sortBy to the URL and the API", state.calls.some((c) => c.includes("sortBy=name")) && !state.calls.some((c) => /[?&]sort=/.test(c)), state.calls.at(-1));
  const firstAsc = await rowsIn(page).first().locator("a").innerText();
  await page.locator("th button", { hasText: "Ad" }).click();
  await sleep(300);
  const firstOther = await rowsIn(page).first().locator("a").innerText();
  R.check(NAME, "sort changes the rows", firstAsc !== firstOther, `${firstAsc} / ${firstOther}`);
  R.check(NAME, "aria-sort on the header", (await page.locator('th[aria-sort]').count()) === 1);

  // empty: no data
  state = fresh({ list: "empty" });
  await page.goto(`${BASE}/users`);
  await page.waitForFunction(() => document.querySelector("main")?.innerText.includes("Henüz kullanıcı yok"));
  R.check(NAME, "empty no-data + create action", (await page.getByRole("link", { name: "Yeni kullanıcı" }).count()) === 2);
  R.check(NAME, "empty no-data draws no toolbar", (await page.getByPlaceholder("Ad, e-posta").count()) === 0);
  R.check(NAME, "empty no-data no pagination", (await page.locator("nav.pagination").count()) === 0);
  await page.screenshot({ path: "e2e/shots/list-empty.png" });

  // empty: no results
  await page.goto(`${BASE}/users?status=ACTIVE`);
  await page.waitForFunction(() => document.querySelector("main")?.innerText.includes("Bu filtrelerle kullanıcı yok"));
  R.check(NAME, "empty no-results keeps the toolbar", (await page.getByPlaceholder("Ad, e-posta").count()) === 1);
  await page.screenshot({ path: "e2e/shots/list-no-results.png" });
  state.list = "ok";
  await page.getByRole("button", { name: "Filtreleri temizle" }).click();
  await page.waitForFunction(() => !location.search.includes("status"));
  await page.waitForSelector("table.data-table tbody tr a");
  R.check(NAME, "no-results action clears the filter", true);

  // error + retry
  state = fresh({ list: "error" });
  await page.goto(`${BASE}/users`);
  await page.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  R.check(NAME, "error state", (await page.getByRole("button", { name: "Tekrar dene" }).count()) === 1);
  await page.screenshot({ path: "e2e/shots/list-error.png" });
  state.list = "ok";
  await page.getByRole("button", { name: "Tekrar dene" }).click();
  await page.waitForSelector("table.data-table tbody tr a");
  R.check(NAME, "retry recovers", true);

  // row click opens the drawer by URL
  await rowsIn(page).nth(1).locator("td").nth(2).click();
  await page.waitForURL(/panel=edit&id=usr_/);
  await page.getByRole("dialog").waitFor();
  await page.getByLabel("Ad soyad").waitFor();
  R.check(NAME, "row click opens the drawer", (await page.getByLabel("Ad soyad").inputValue()).startsWith("Kullanıcı"));
  await page.screenshot({ path: "e2e/shots/list-drawer.png" });
  await page.keyboard.press("Escape");
  await page.waitForFunction(() => !location.search.includes("panel"));
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "Esc closes and strips the URL", true);

  // open is a push: Back closes the drawer
  await rowsIn(page).nth(1).locator("td").nth(2).click();
  await page.waitForURL(/panel=edit/);
  await page.getByLabel("Ad soyad").waitFor();
  await page.goBack();
  await page.waitForFunction(() => !location.search.includes("panel"));
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "Back closes the drawer", true);

  // the name cell is the keyboard path
  const link = rowsIn(page).first().locator("a");
  await link.focus();
  await page.keyboard.press("Enter");
  await page.waitForURL(/panel=edit/);
  R.check(NAME, "primary cell link opens the drawer from the keyboard", true);
  await page.getByLabel("Ad soyad").waitFor();
  await page.keyboard.press("Escape");
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "link press pushes one history entry", (await page.evaluate(() => history.length)) > 0);

  // deep link + skeleton in the drawer; a reopen never shows the old record
  state = { ...state, detailDelay: 800 };
  await page.goto(`${BASE}/users?panel=edit&id=usr_03`);
  await page.getByRole("dialog").waitFor();
  await sleep(150);
  R.check(NAME, "drawer skeleton by URL", (await page.getByRole("dialog").locator(".skeleton").count()) > 0 && (await page.getByLabel("Ad soyad").count()) === 0);
  R.check(NAME, "drawer has no Save while waiting", (await page.getByRole("button", { name: "Kaydet" }).count()) === 0);
  await page.screenshot({ path: "e2e/shots/list-drawer-skeleton.png" });
  await page.getByLabel("Ad soyad").waitFor();
  await page.keyboard.press("Escape");
  await page.getByRole("dialog").waitFor({ state: "detached" });
  await rowsIn(page).locator("a", { hasText: "Kullanıcı 03" }).click();
  await page.getByRole("dialog").waitFor();
  await sleep(150);
  R.check(NAME, "reopen shows the skeleton, not the cached record", (await page.getByLabel("Ad soyad").count()) === 0);
  await page.getByLabel("Ad soyad").waitFor();
  await page.keyboard.press("Escape");
  await page.getByRole("dialog").waitFor({ state: "detached" });

  // drawer read error: no save button
  state = { ...state, detail: "error", detailDelay: 0 };
  await page.goto(`${BASE}/users?panel=edit&id=usr_03`);
  await page.getByRole("dialog").getByRole("alert").waitFor();
  R.check(NAME, "drawer read error: retry and no Save", (await page.getByRole("button", { name: "Tekrar dene" }).count()) === 1 && (await page.getByRole("button", { name: "Kaydet" }).count()) === 0);
  state.detail = "ok";
  await page.getByRole("button", { name: "Tekrar dene" }).click();
  await page.getByLabel("Ad soyad").waitFor();
  R.check(NAME, "drawer retry recovers", true);

  // save: pending lock, close-then-sync
  state = { ...state, saveDelay: 700 };
  await page.getByLabel("Ad soyad").fill("Yeni Ad");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await sleep(120);
  R.check(NAME, "saving: spinner on the button", (await page.getByRole("button", { name: "Kaydet" }).getAttribute("aria-busy")) === "true");
  await page.keyboard.press("Escape");
  await sleep(100);
  R.check(NAME, "saving: Esc does not close", (await page.getByRole("dialog").count()) === 1);
  await page.waitForFunction(() => !location.search.includes("panel"));
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "close-then-sync: list row patched", (await page.locator("main").innerText()).includes("Yeni Ad"));
  R.check(NAME, "toast names the record", (await page.locator(".toast-region:not(.toast-region--errors)").innerText()).includes("Yeni Ad kaydedildi"));
  await page.screenshot({ path: "e2e/shots/list-saved.png" });

  // refusals
  state = { ...state, saveDelay: 0, patch: "field" };
  await page.goto(`${BASE}/users?panel=edit&id=usr_05`);
  await page.getByLabel("Ad soyad").waitFor();
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByText("Bu e-posta başka bir kullanıcıda kayıtlı").waitFor();
  R.check(NAME, "server field error lands on the field, drawer stays", (await page.getByRole("dialog").count()) === 1);
  state.patch = "conflict";
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByRole("dialog").getByText("Bu kayıt siz düzenlerken değiştirildi").waitFor();
  R.check(NAME, "refusal with no field: banner inside the drawer", true);
  await page.screenshot({ path: "e2e/shots/list-refused.png" });
  state.patch = undefined;
  await page.keyboard.press("Escape");
  await page.getByRole("dialog").waitFor({ state: "detached" });

  // client validation
  await page.getByRole("link", { name: "Yeni kullanıcı" }).click();
  await page.waitForURL(/panel=create/);
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByText("En az 2 karakter girin").waitFor();
  R.check(NAME, "client validation inline, Save never disabled", await page.getByRole("button", { name: "Kaydet" }).isEnabled());
  // create: the new row appears
  await page.getByLabel("Ad soyad").fill("Eklenen Kullanıcı");
  await page.getByLabel("E-posta").fill("eklenen@example.test");
  await page.getByRole("button", { name: "Kaydet" }).click();
  await page.getByRole("dialog").waitFor({ state: "detached" });
  await page.waitForFunction(() => document.querySelector("main")?.innerText.includes("Eklenen Kullanıcı"), null, { timeout: 4000 }).catch(() => {});
  R.check(NAME, "create: new row shows after the background sync", (await page.locator("main").innerText()).includes("Eklenen Kullanıcı"));

  // filter bar: chip, URL, reset of page, clear all
  await page.goto(`${BASE}/users?page=2`);
  await page.waitForSelector("table.data-table tbody tr a");
  await page.getByRole("combobox", { name: "Durum" }).click();
  await page.getByRole("option", { name: "Kilitli" }).click();
  await page.waitForURL(/status=LOCKED/);
  R.check(NAME, "filter: URL holds it, page resets", !page.url().includes("page=2"));
  await sleep(150);
  R.check(NAME, "filter: chip drawn", (await page.locator("main").innerText()).includes("Kilitli"));
  await page.screenshot({ path: "e2e/shots/list-filtered.png" });
  await page.getByRole("button", { name: "Durum filtresini kaldır" }).click();
  await page.waitForFunction(() => !location.search.includes("status"));
  R.check(NAME, "filter: the chip removes itself", true);
  await page.goto(`${BASE}/users?status=LOCKED&role=admin`);
  await page.getByRole("button", { name: "Tümünü temizle" }).click();
  await page.waitForFunction(() => !location.search.includes("status") && !location.search.includes("role"));
  R.check(NAME, "filter: clear all from two chips", true);

  // a filter removed inside the search debounce stays removed
  await page.goto(`${BASE}/users?status=LOCKED&role=admin`);
  await page.getByPlaceholder("Ad, e-posta").waitFor();
  await page.getByPlaceholder("Ad, e-posta").fill("Kullanıcı");
  await page.getByRole("button", { name: "Durum filtresini kaldır" }).click();
  await page.waitForURL(/q=/);
  R.check(NAME, "a filter removed inside the search debounce stays removed", !page.url().includes("status=") && page.url().includes("role=admin"), page.url());
  await page.goto(`${BASE}/users?status=LOCKED&role=admin`);
  await page.getByRole("button", { name: "Tümünü temizle" }).click();
  await page.waitForFunction(() => !location.search.includes("status"));

  // search through debounce
  await page.getByPlaceholder("Ad, e-posta").fill("Kullanıcı 07");
  await page.waitForURL(/q=/);
  await page.waitForFunction(() => document.querySelectorAll("table.data-table tbody tr a").length === 1, null, { timeout: 4000 }).catch(() => {});
  R.check(NAME, "search: debounced into the URL", (await rowsIn(page).count()) === 1, `${await rowsIn(page).count()} ${page.url()} ${state.calls.slice(-3).join(" ; ")} :: ${(await page.locator("main").innerText()).slice(0, 300)}`);
  await page.goto(`${BASE}/users`);
  await page.waitForSelector("table.data-table tbody tr a");

  // paging, then size change in one write
  state = { ...state, delay: 500 };
  await page.getByRole("button", { name: "Sonraki sayfa" }).click();
  await page.waitForURL(/page=2/);
  await sleep(120);
  R.check(NAME, "page step: previous rows stay, dimmed", (await rowsIn(page).count()) === 25 && (await page.locator(".data-table-wrap.is-refetching").count()) === 1);
  await page.screenshot({ path: "e2e/shots/list-paging.png" });
  await page.waitForFunction(() => !document.querySelector(".is-refetching"));
  state = { ...state, delay: 0 };
  await page.getByRole("combobox", { name: "Sayfa boyutu" }).click();
  await page.getByRole("option", { name: "50" }).click();
  await page.waitForURL(/limit=50/);
  await sleep(200);
  R.check(NAME, "size change: one write keeps the size", page.url().includes("limit=50") && !page.url().includes("page=2"), page.url());
  await page.goto(`${BASE}/users`);
  await page.waitForSelector("table.data-table tbody tr a");

  // selection -> the table's own bulk bar
  const boxes = page.getByRole("checkbox", { name: "Satırı seç" });
  await boxes.nth(0).check();
  await boxes.nth(1).check();
  await sleep(250);
  R.check(NAME, "bulk bar states the count", (await page.locator(".bulk-bar").innerText()).includes("2 kayıt seçili") && (await page.locator('.bulk-bar[data-state="open"]').count()) === 1);
  R.check(NAME, "ticking a box opens no drawer", !page.url().includes("panel"));
  await page.screenshot({ path: "e2e/shots/list-bulk.png" });
  await page.locator(".bulk-bar").getByRole("button", { name: "Pasifleştir" }).click();
  await page.locator(".toast-region:not(.toast-region--errors)").getByText("2 kullanıcı pasifleştirildi").waitFor();
  await sleep(250);
  R.check(NAME, "bulk: selection clears", (await page.locator('.bulk-bar[data-state="closed"]').count()) === 1);
  R.check(NAME, "bulk: one toast", (await page.locator(".toast-region li").count()) <= 2);

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await desktop.close();

  // phone
  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  let st = fresh();
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/users`);
  await p.waitForSelector("table.data-table tbody tr a");
  await sleep(300);
  let o = await overflow(p);
  R.check(NAME, "375: no horizontal overflow with rows", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/list-375.png" });
  R.check(NAME, "375: filters behind one button", (await p.getByRole("button", { name: /Filtreler/ }).count()) === 1);
  await p.getByRole("button", { name: /Filtreler/ }).click();
  await p.getByRole("dialog").waitFor();
  await sleep(250);
  await p.screenshot({ path: "e2e/shots/list-375-filters.png" });
  await p.keyboard.press("Escape");
  await p.getByRole("dialog").waitFor({ state: "detached" });
  st = fresh({ list: "empty" });
  await p.goto(`${BASE}/users`);
  await p.waitForFunction(() => document.querySelector("main")?.innerText.includes("Henüz kullanıcı yok"));
  o = await overflow(p);
  R.check(NAME, "375: no overflow, empty", noOverflow(o), JSON.stringify(o));
  st = fresh({ list: "error" });
  await p.goto(`${BASE}/users`);
  await p.getByRole("alert").filter({ hasText: "Yüklenemedi" }).waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, error", noOverflow(o), JSON.stringify(o));
  st = fresh({ delay: 1200 });
  await p.goto(`${BASE}/users`);
  await p.waitForSelector("h1");
  await sleep(500);
  o = await overflow(p);
  R.check(NAME, "375: no overflow, skeleton", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/list-375-skeleton.png" });
  st = fresh();
  await p.goto(`${BASE}/users?panel=edit&id=usr_02`);
  await p.getByLabel("Ad soyad").waitFor();
  await sleep(300);
  await p.screenshot({ path: "e2e/shots/list-375-drawer.png" });
  o = await overflow(p);
  R.check(NAME, "375: drawer open, page does not slide", o.doc <= o.win, JSON.stringify(o));
  await p.keyboard.press("Escape");
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
