// Inertia application for the tech/org FQDN. It resolves pages from src/pages/tech/org only.
import { bootSurfaceInertiaApp } from "@/inertia/surface";

void bootSurfaceInertiaApp(
  import.meta.glob("../../pages/tech/org/**/*.tsx", { eager: true }),
  "tech/org",
);
