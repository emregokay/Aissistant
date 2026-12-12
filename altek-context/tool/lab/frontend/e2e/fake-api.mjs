// The lab's fake API: the backend's envelope, served through Playwright's page.route. Generic data only.
const STATUSES = ["ACTIVE", "ACTIVE", "ACTIVE", "INVITED", "LOCKED", "SUSPENDED", "DISABLED"];
const ROLES = ["admin", "editor", "viewer"];
const pad = (n) => String(n).padStart(2, "0");
export const makeUsers = (n = 60) =>
  Array.from({ length: n }, (_, i) => ({
    id: `usr_${pad(i + 1)}`,
    name: `Kullanıcı ${pad(i + 1)}`,
    email: `kullanici${pad(i + 1)}@example.test`,
    role: ROLES[i % 3],
    status: STATUSES[i % 7],
    createdAt: new Date(Date.UTC(2026, 9, 28 - (i % 25), 9, i)).toISOString(),
    updatedAt: new Date(Date.UTC(2026, 10, 1, 9, i)).toISOString(),
    updatedBy: "Örnek Yönetici",
    lifecycle: [
      { label: "Davet edildi", at: "2026-10-01T09:00:00.000Z" },
      { label: "Hesabı açtı", at: "2026-10-02T09:00:00.000Z" },
      { label: "İlk oturum", at: null },
    ],
    sync: { status: i === 2 ? "failed" : "ok", at: "2026-11-01T09:00:00.000Z", error: i === 2 ? "Dizin yanıt vermedi" : null },
    source: [{ label: "Kaynak", value: "Dizin aktarımı" }, { label: "Aktarım no", value: `AKT-${pad(i + 1)}` }],
  }));

export const json = (route, status, body, delay = 0) =>
  new Promise((resolve) =>
    setTimeout(() => resolve(route.fulfill({ status, contentType: "application/json", headers: { "x-request-id": "req_lab_1" }, body: JSON.stringify(body) }).catch(() => {})), delay),
  );
export const ok = (data, meta) => (meta ? { data, meta } : { data });
export const fail = (code, message, details) => ({ error: { code, message, ...(details ? { details } : {}), requestId: "req_lab_1" } });
export const paged = (rows, q) => {
  const page = Number(q.get("page") ?? 1);
  const limit = Number(q.get("limit") ?? 25);
  const total = rows.length;
  const totalPages = Math.max(1, Math.ceil(total / limit));
  return ok(rows.slice((page - 1) * limit, page * limit), { pagination: { page, limit, total, totalPages, hasNext: page < totalPages, hasPrev: page > 1 } });
};
/** Sorts only by sortBy + sortOrder, like the backend; an unknown `sort` param is ignored. */
export const sorted = (rows, q) => {
  const by = q.get("sortBy");
  if (!by) return rows;
  const dir = q.get("sortOrder") === "asc" ? 1 : -1;
  return [...rows].sort((a, b) => (a[by] < b[by] ? -dir : a[by] > b[by] ? dir : 0));
};
