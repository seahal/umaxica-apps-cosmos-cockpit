import { useEffect, useState } from "react";

import RadioGroup from "@/components/ui/RadioGroup";
import { csrfToken } from "@/lib/request";
import { applyTheme, persistTheme, watchSystemTheme, type Theme } from "@/lib/theme";
import type { ChromeThemeControls } from "@/types/inertia";

const THEME_ORDER: Theme[] = ["system", "light", "dark"];

export default function ThemeControls({ controls }: { controls: ChromeThemeControls }) {
  const [saved, setSaved] = useState<{ controls: ChromeThemeControls; theme: Theme }>();
  const [saving, setSaving] = useState(false);
  // Each server-rendered page supplies its own effective theme, including request overrides.
  const theme = saved?.controls === controls ? saved.theme : controls.current_theme;

  useEffect(() => {
    applyTheme(theme);
    return watchSystemTheme(() => theme);
  }, [theme]);

  if (controls.hidden) {
    return null;
  }

  const select = async (next: Theme) => {
    setSaving(true);
    try {
      const stored = await persistTheme(controls.endpoint_url, next, csrfToken());
      if (stored) {
        setSaved({ controls, theme: stored });
      }
    } finally {
      setSaving(false);
    }
  };

  return (
    <RadioGroup
      label={controls.title}
      description={controls.description}
      value={theme}
      isDisabled={saving}
      onChange={(next) => void select(next)}
      options={THEME_ORDER.map((option) => ({
        value: option,
        label: controls.options[option],
      }))}
    />
  );
}
