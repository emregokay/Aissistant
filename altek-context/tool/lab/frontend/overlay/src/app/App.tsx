import { QueryClientProvider } from "@tanstack/react-query";
import { RouterProvider } from "react-router/dom";
import { ThemeProvider } from "@altek/ui";
import { Toaster } from "@altek/ui/components/feedback/Toaster";
import { TooltipProvider } from "@altek/ui/components/ui/Tooltip";
import { router } from "@/app/router";
import { queryClient } from "@/lib/query/queryClient";

// Step 3: ThemeProvider once at the root. Toaster beside the router: a toast survives its navigation.
export function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <ThemeProvider>
        <TooltipProvider>
          <RouterProvider router={router} />
          <Toaster />
        </TooltipProvider>
      </ThemeProvider>
    </QueryClientProvider>
  );
}
