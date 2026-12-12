import { json, ok, fail, paged, makeUsers } from "./fake-api.mjs";
import { BASE, isApi, noOverflow, overflow, sleep, watch } from "./lib.mjs";

const NAME = "Sihirbaz";
export function server(state) {
  return async (route) => {
    const req = route.request();
    const url = new URL(req.url());
    const path = url.pathname.replace(/^\/api/, "");
    const m = req.method();
    state.calls.push(`${m} ${path}`);
    if (path === "/teams/options") {
      if (state.teams === "error") return json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"));
      return json(route, 200, ok([{ value: "t1", label: "Satış" }, { value: "t2", label: "Destek" }, { value: "t3", label: "Finans" }]), state.teamsDelay ?? 0);
    }
    if (path === "/users/validate") {
      if (state.validate === "field") return json(route, 400, fail("VALIDATION_ERROR", "Validation failed", { fieldErrors: { email: ["Bu e-posta kayıtlı"] } }), state.validateDelay ?? 0);
      if (state.validate === "refused") return json(route, 503, fail("SERVICE_UNAVAILABLE", "Service temporarily unavailable"));
      return json(route, 200, ok({ ok: true }), state.validateDelay ?? 0);
    }
    if (path === "/users" && m === "GET") return json(route, 200, paged(state.users, url.searchParams));
    if (path === "/users" && m === "POST") {
      if (state.create === "field") return json(route, 400, fail("VALIDATION_ERROR", "Validation failed", { fieldErrors: { email: ["Bu e-posta az önce alındı"] } }));
      const u = { ...makeUsers(1)[0], id: "usr_new", ...req.postDataJSON(), status: "INVITED" };
      state.users.unshift(u);
      return json(route, 201, ok(u), state.createDelay ?? 0);
    }
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  };
}
export const fresh = (o = {}) => ({ calls: [], users: makeUsers(5), ...o });
const fillDetails = async (page) => {
  await page.getByLabel("Ad soyad").fill("Sihirbaz Kullanıcı");
  await page.getByLabel("E-posta").fill("sihirbaz@example.test");
};

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let state = fresh({ validateDelay: 500 });
  await page.route(isApi, (route) => server(state)(route));

  await page.goto(`${BASE}/users/new`);
  await page.getByLabel("Ad soyad").waitFor();
  R.check(NAME, "renders: title, stepper with four steps", (await page.locator("h1").innerText()) === "Yeni kullanıcı" && (await page.locator(".stepper li").count()) === 4);
  R.check(NAME, "step 1: no Back", (await page.getByRole("button", { name: "Geri" }).count()) === 0);
  await page.screenshot({ path: "e2e/shots/wizard-1.png" });

  // client validation first: no round trip
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByText("En az 2 karakter girin").waitFor();
  R.check(NAME, "client errors first, no request", !state.calls.includes("POST /users/validate"));

  // server validation on Next
  await fillDetails(page);
  await page.getByRole("button", { name: "İleri" }).click();
  await sleep(120);
  R.check(NAME, "Next keeps its label with loading", (await page.getByRole("button", { name: "İleri" }).getAttribute("aria-busy")) === "true");
  await page.getByLabel("Rol").waitFor();
  R.check(NAME, "server validate ran", state.calls.includes("POST /users/validate"));
  await page.screenshot({ path: "e2e/shots/wizard-2.png" });

  // Back keeps values and never validates
  state.calls = [];
  await page.getByRole("button", { name: "Geri" }).click();
  await page.getByLabel("Ad soyad").waitFor();
  R.check(NAME, "Back keeps values, no validate", (await page.getByLabel("Ad soyad").inputValue()) === "Sihirbaz Kullanıcı" && state.calls.length === 0);
  // server refusal on the field
  state = { ...state, validate: "field", validateDelay: 0 };
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByText("Bu e-posta kayıtlı").waitFor();
  R.check(NAME, "server field error: same step, on the field", (await page.getByLabel("E-posta").count()) === 1);
  state.validate = "refused";
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByText("Servise şu an ulaşılamıyor").waitFor();
  R.check(NAME, "refusal without a field: banner in the card", true);
  await page.screenshot({ path: "e2e/shots/wizard-refused.png" });
  state.validate = undefined;
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByLabel("Rol").waitFor();
  await page.getByRole("button", { name: "İleri" }).click();

  // access: combobox with options from a lookup
  await page.getByText("Ekipler").waitFor();
  await sleep(50);
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByText("En az bir ekip seçin").waitFor();
  R.check(NAME, "access: empty selection refused", true);
  await page.getByRole("combobox", { name: /Ekipler/ }).click();
  await page.getByRole("option", { name: "Destek" }).click();
  await page.keyboard.press("Escape");
  await page.getByRole("button", { name: "İleri" }).click();

  // review: every step's answers, edit-jump returns straight back
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).waitFor();
  const review = await page.locator("main").innerText();
  R.check(NAME, "review shows the answers", review.includes("Sihirbaz Kullanıcı") && review.includes("sihirbaz@example.test") && review.includes("İzleyici") && review.includes("1 ekip"), review);
  await page.screenshot({ path: "e2e/shots/wizard-review.png" });
  await page.getByRole("button", { name: "Düzenle" }).nth(1).click();
  await page.getByLabel("Rol").waitFor();
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).waitFor();
  R.check(NAME, "edit-jump returns straight to the review", true);

  // stepper: a reached step is reachable
  await page.locator(".stepper button").first().click();
  await page.getByLabel("Ad soyad").waitFor();
  R.check(NAME, "stepper visits a reached step", true);
  await page.locator(".stepper button").last().click();
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).waitFor();

  // exit guard
  await page.locator('a[href="/users"]').first().click();
  await page.getByRole("dialog").getByText("Bu kullanıcı bırakılsın mı?").waitFor();
  R.check(NAME, "exit guard asks", page.url().endsWith("/users/new"));
  await page.screenshot({ path: "e2e/shots/wizard-guard.png" });
  await page.getByRole("button", { name: "Kal" }).click();
  await page.getByRole("dialog").waitFor({ state: "detached" });
  R.check(NAME, "Kal keeps the review", (await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).count()) === 1);

  // create: server field error jumps to the offending step
  state = { ...state, create: "field" };
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).click();
  await page.getByText("Bu e-posta az önce alındı").waitFor();
  R.check(NAME, "submit refusal: first offending step, inline", (await page.getByLabel("E-posta").count()) === 1);
  state.create = undefined;
  await page.getByLabel("E-posta").fill("baska@example.test");
  await page.getByRole("button", { name: "İleri" }).click();
  await page.getByLabel("Rol").waitFor();
  await page.locator(".stepper button").last().click();

  // close-then-sync: the guard does not catch our own navigation
  state = { ...state, createDelay: 300 };
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).waitFor();
  await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).click();
  await sleep(100);
  R.check(NAME, "create: pending on the fixed label", (await page.getByRole("button", { name: "Kullanıcıyı oluştur" }).getAttribute("aria-busy")) === "true");
  await page.waitForURL(/\/users$/);
  R.check(NAME, "create: no guard on our own navigation", (await page.getByRole("dialog").count()) === 0);
  await page.locator(".toast-region:not(.toast-region--errors)").getByText("Sihirbaz Kullanıcı oluşturuldu").waitFor();
  await page.getByRole("link", { name: "Sihirbaz Kullanıcı" }).waitFor();
  R.check(NAME, "create: toast on the list, the row is there", true);
  // the lookup: a pending and a failed catalogue say so inside the field
  const ctx2 = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: "tr-TR" });
  const page2 = await ctx2.newPage();
  watch(page2, bag);
  let st2 = fresh({ teams: "error" });
  await page2.route(isApi, (route) => server(st2)(route));
  await page2.goto(`${BASE}/users/new`);
  await fillDetails(page2);
  await page2.getByRole("button", { name: "İleri" }).click();
  await page2.getByLabel("Rol").waitFor();
  await page2.getByRole("button", { name: "İleri" }).click();
  await page2.getByRole("combobox", { name: /Ekipler/ }).click();
  await page2.getByText("Ekipler okunamadı.").waitFor();
  R.check(NAME, "lookup failed: the field says so", true);
  await page2.screenshot({ path: "e2e/shots/wizard-lookup-failed.png" });
  await ctx2.close();

  R.check(NAME, "console clean (desktop)", bag.length === 0, bag.join(" || "));
  await ctx.close();

  const phone = await browser.newContext({ viewport: { width: 375, height: 812 }, hasTouch: true, isMobile: true, locale: "tr-TR" });
  const p = await phone.newPage();
  const bagP = [];
  watch(p, bagP);
  const st = fresh();
  await p.route(isApi, (route) => server(st)(route));
  await p.goto(`${BASE}/users/new`);
  await p.getByLabel("Ad soyad").waitFor();
  await sleep(300);
  let o = await overflow(p);
  R.check(NAME, "375: no overflow, step 1", noOverflow(o), JSON.stringify(o));
  await p.screenshot({ path: "e2e/shots/wizard-375.png", fullPage: true });
  await p.getByRole("button", { name: "İleri" }).click();
  await p.getByText("En az 2 karakter girin").waitFor();
  o = await overflow(p);
  R.check(NAME, "375: no overflow, errors", noOverflow(o), JSON.stringify(o));
  R.check(NAME, "console clean (375)", bagP.length === 0, bagP.join(" || "));
  await phone.close();
}
