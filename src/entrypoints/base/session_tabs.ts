import { synchronizeBaseAppSessionTabs } from "@/features/base/session_tabs";

synchronizeBaseAppSessionTabs((fromAnotherTab) => {
  // Standalone ceremony documents only load Inertia when there is history to invalidate.
  void import("@inertiajs/react")
    .then(({ router }) => router.clearHistory())
    .catch(() => undefined)
    .finally(() => {
      if (fromAnotherTab) {
        window.location.reload();
      }
    });
});
