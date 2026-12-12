import { createBrowserRouter, Outlet, useNavigation, type RouteObject } from "react-router";
import { RouteFallback } from "@altek/ui/components/feedback/PageSkeleton";
import { DrawerTitleProbe, HeldPressProbe, SelectCornerProbe } from "@/app/LabProbes";
import { PageShell } from "@altek/ui/components/layout/PageShell";
import { analyticsRoutes } from "@/features/analytics/routes";
import { settingsRoutes } from "@/features/settings/routes";
import { teamRoutes } from "@/features/team/routes";
import { usersRoutes } from "@/features/users/routes";

export type PageType = "hub" | "list" | "record" | "editor" | "settings" | "wizard" | "report" | "result";
export interface RouteHandle {
  pageType: PageType;
}

/** The lab's shell: one <main>, its own scroller. The kit's AppNavbar and AppSidebar are not the subject here. */
function AppLayout() {
  const navigation = useNavigation();
  return (
    <main id="main" className="h-dvh overflow-y-auto bg-app" aria-busy={navigation.state === "loading" || undefined}>
      <Outlet />
    </main>
  );
}

/** A screen the examples link to and do not show. */
function Elsewhere() {
  return (
    <PageShell title="Başka bir ekran">
      <p className="text-sm text-fg-muted">Laboratuvarda karşılığı olmayan bir bağlantı.</p>
    </PageShell>
  );
}

const settings = settingsRoutes[0];
if (settings?.children) {
  settings.children.push({ path: "domains", handle: { pageType: "settings" } satisfies RouteHandle, Component: Elsewhere });
  settings.children.push({ path: "roles", handle: { pageType: "settings" } satisfies RouteHandle, Component: Elsewhere });
}

const routes: RouteObject[] = [
  {
    element: <AppLayout />,
    ...(location.search.includes("lab-no-hydrate") ? {} : { hydrateFallbackElement: <RouteFallback /> }),
    children: [...usersRoutes, ...teamRoutes, ...analyticsRoutes, ...settingsRoutes,
      { path: "/lab/drawer-title", handle: { pageType: "result" } satisfies RouteHandle, Component: DrawerTitleProbe },
      { path: "/lab/select-corner", handle: { pageType: "result" } satisfies RouteHandle, Component: SelectCornerProbe },
      { path: "/lab/press", handle: { pageType: "result" } satisfies RouteHandle, Component: HeldPressProbe },
      { path: "*", handle: { pageType: "result" } satisfies RouteHandle, Component: Elsewhere }],
  },
];

export const router = createBrowserRouter(routes);
