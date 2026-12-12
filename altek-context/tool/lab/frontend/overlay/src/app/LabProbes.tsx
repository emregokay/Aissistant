import { useEffect, useState } from "react";
import type { ColumnDef } from "@tanstack/react-table";
import { DataTable, selectColumn } from "@altek/ui/components/data/DataTable";
import { Drawer } from "@altek/ui/components/feedback/Drawer";
import { DrawerHeaderSkeleton } from "@altek/ui/components/feedback/PageSkeleton";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { Button } from "@altek/ui/components/ui/Button";
import { Menu } from "@altek/ui/components/ui/Menu";
import { useSingleFlight } from "@/hooks/useSingleFlight";
import { api } from "@/lib/api/client";

/** Lab only, not in any doc: what the kit does when it is used the way a standard or a type suggests. */
export function DrawerTitleProbe() {
  return <Drawer open onOpenChange={() => {}} title={<DrawerHeaderSkeleton />}>x</Drawer>;
}

interface Row { id: string; name: string }
const columns: Array<ColumnDef<Row, unknown>> = [
  selectColumn<Row>(),
  { accessorKey: "name", header: "Ad", meta: { label: "Ad", card: "title", filterVariant: "multi-select", pinnable: true } },   // compiles; the kit reads neither
  { id: "actions", meta: { label: "İşlemler", card: "corner" }, cell: () => <Menu actions={[{ label: "Sil", onSelect: () => {} }]} /> },
];

export function SelectCornerProbe() {
  return (
    <PageShell title="Probe">
      <DataTable caption="Probe" columns={columns} getRowId={(r) => r.id} rows={[{ id: "1", name: "Satır" }]}
        selection={{}} onSelectionChange={() => {}} bulkActions={() => null} />
    </PageShell>
  );
}

interface Quote { guests: number }

/** standards/write-safety.md §No press is lost, as written there. `?drop` is its violating twin: the silent return the browser check must catch. */
export function HeldPressProbe() {
  const drop = location.search.includes("drop");
  const [guests, setGuests] = useState(2);
  const [quote, setQuote] = useState<Quote | null>(null);
  const [quoting, setQuoting] = useState(true);
  const [failure, setFailure] = useState<string | null>(null);
  const [done, setDone] = useState(false);
  const [held, setHeld] = useState(false);
  useEffect(() => {
    const ctrl = new AbortController();
    setQuoting(true);
    api.get<Quote>("/lab/quote", { params: { guests }, signal: ctrl.signal })
      .then((q) => { setQuote(q); setFailure(null); setQuoting(false); })
      .catch((error: unknown) => {
        if (error instanceof DOMException && error.name === "AbortError") return;
        setFailure("Fiyat alınamadı.");
        setQuoting(false);
      });
    return () => ctrl.abort();
  }, [guests]);
  const book = useSingleFlight(() => api.post("/lab/book", { guests: quote?.guests }).then(() => setDone(true)));
  const press = () => {
    if (quoting) { if (!drop) setHeld(true); return; }   // the answer is on its way: the press holds
    if (failure || !quote) return;                       // the answer said no, and its sentence is on screen
    void book();
  };
  useEffect(() => {
    if (!held || quoting) return;
    setHeld(false);
    press();                                             // reads this render's answer
    // eslint-disable-next-line react-hooks/exhaustive-deps -- only the answer's arrival may fire it
  }, [held, quoting]);
  return (
    <PageShell title="Probe">
      <button type="button" onClick={() => setGuests((n) => n + 1)}>Bir kişi daha</button>
      {failure ? <p role="alert">{failure}</p> : null}
      <Button variant="primary" loading={held} onClick={press}>Rezervasyon yap</Button>
      {done ? <p>Gönderildi</p> : null}
    </PageShell>
  );
}
