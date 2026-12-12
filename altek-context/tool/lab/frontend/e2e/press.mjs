import { json, ok, fail } from "./fake-api.mjs";
import { BASE, isApi, sleep, watch } from "./lib.mjs";

// standards/write-safety.md §No press is lost: a press while the data it needs loads holds, and fires on the answer.
const NAME = "Basış";
const gated = () => {
  let open;
  const gate = new Promise((resolve) => { open = resolve; });
  return { gate, open };
};

export async function run(browser, R) {
  const ctx = await browser.newContext({ viewport: { width: 1280, height: 800 }, locale: "tr-TR" });
  const page = await ctx.newPage();
  const bag = [];
  watch(page, bag);
  let hold = gated();
  let answer = "ok";
  let writes = [];
  await page.route(isApi, async (route) => {
    const url = new URL(route.request().url());
    const path = url.pathname.replace(/^\/api/, "");
    if (path === "/lab/quote") {
      await hold.gate;
      return answer === "ok" ? json(route, 200, ok({ guests: Number(url.searchParams.get("guests")) })) : json(route, 500, fail("INTERNAL_ERROR", "Internal Server Error"));
    }
    if (path === "/lab/book") {
      writes.push(route.request().postDataJSON());
      return json(route, 201, ok({ id: "b1" }));
    }
    return json(route, 404, fail("NOT_FOUND", "Route not found"));
  });
  const button = page.getByRole("button", { name: "Rezervasyon yap" });
  const open = async (path = "/lab/press", state = "ok") => {
    hold = gated();
    answer = state;
    writes = [];
    await page.goto(`${BASE}${path}`);
    await button.waitFor();
  };

  await open();
  await button.click();
  await sleep(200);
  R.check(NAME, "a press while the price loads sends nothing yet", writes.length === 0, JSON.stringify(writes));
  R.check(NAME, "the control says it is working while the press holds", (await button.getAttribute("aria-busy")) === "true");
  await button.click({ force: true });
  hold.open();
  await page.getByText("Gönderildi").waitFor();
  R.check(NAME, "the answer fires the held press, once, whatever else was pressed", writes.length === 1, JSON.stringify(writes));
  R.check(NAME, "the control stops saying it is working", (await button.getAttribute("aria-busy")) === null);

  await open();
  hold.open();
  await sleep(200);
  await button.click();
  await page.getByText("Gönderildi").waitFor();
  R.check(NAME, "a press after the answer goes at once", writes.length === 1, JSON.stringify(writes));

  await open("/lab/press", "error");
  await button.click();
  hold.open();
  await page.getByRole("alert").filter({ hasText: "Fiyat alınamadı." }).waitFor();
  await sleep(200);
  R.check(NAME, "an answer that fails stops the press where the person is looking", writes.length === 0 && (await button.getAttribute("aria-busy")) === null, JSON.stringify(writes));

  await open();
  await button.click();
  await page.getByRole("button", { name: "Bir kişi daha" }).click();
  hold.open();
  await page.getByText("Gönderildi").waitFor();
  R.check(NAME, "a choice changed while the press holds gets the answer for that choice", writes.length === 1 && writes[0]?.guests === 3, JSON.stringify(writes));

  await open("/lab/press?drop");
  await button.click();
  hold.open();
  await sleep(600);
  R.check(NAME, "the violating twin, `if (loading) return`, loses the press: this check can go red", writes.length === 0, JSON.stringify(writes));

  R.check(NAME, "no console error or React warning", bag.filter((line) => !line.includes("500")).length === 0, bag.join(" | "));
  await ctx.close();
}
