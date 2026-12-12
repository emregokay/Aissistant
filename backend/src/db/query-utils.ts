export const buildPagination = (q: { page: number; limit: number }) => ({ skip: (q.page - 1) * q.limit, take: q.limit });
export const buildOrder = (q: { sort?: string; order?: "asc" | "desc" }, fallback: string) => ({ [q.sort ?? fallback]: q.order ?? "desc" });
