import { useState, type SubmitEvent } from "react";

import Button from "@/components/ui/Button";
import RadioGroup from "@/components/ui/RadioGroup";

type Decision = "keep" | "adopt";

export type ExperienceReviewProps = {
  items: {
    field: string;
    label: string;
    account_value: string;
    browser_value: string;
  }[];
  account_label: string;
  browser_label: string;
  keep_label: string;
  adopt_label: string;
  skip_label: string;
};

export default function ExperienceReview({
  items,
  account_label: accountLabel,
  browser_label: browserLabel,
  keep_label: keepLabel,
  adopt_label: adoptLabel,
  skip_label: skipLabel,
  busy,
  submitLabel,
  onReview,
  onSkip,
}: ExperienceReviewProps & {
  busy: boolean;
  submitLabel: string;
  onReview: (decisions: Record<string, Decision>) => void;
  onSkip: () => void;
}) {
  const [draft, setDraft] = useState<Record<string, Decision>>({});

  const submit = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();
    const decisions = Object.fromEntries(items.map(({ field }) => [field, draft[field] ?? "keep"]));
    onReview(decisions);
  };

  return (
    <form
      className="flex flex-col gap-6"
      onSubmit={submit}
    >
      <div className="divide-y divide-line rounded-2xl border border-line bg-surface">
        {items.map((item) => (
          <div
            key={item.field}
            className="p-4 sm:p-5"
          >
            <RadioGroup
              label={item.label}
              value={draft[item.field] ?? "keep"}
              isDisabled={busy}
              onChange={(decision) =>
                setDraft((current) => ({ ...current, [item.field]: decision }))
              }
              options={[
                {
                  value: "keep",
                  label: keepLabel,
                  description: ` ${accountLabel} — ${item.account_value}`,
                },
                {
                  value: "adopt",
                  label: adoptLabel,
                  description: ` ${browserLabel} — ${item.browser_value}`,
                },
              ]}
            />
          </div>
        ))}
      </div>

      <div className="flex flex-wrap items-center gap-3">
        <Button
          type="submit"
          isDisabled={busy}
        >
          {submitLabel}
        </Button>
        <Button
          type="button"
          variant="secondary"
          isDisabled={busy}
          onPress={onSkip}
        >
          {skipLabel}
        </Button>
      </div>
    </form>
  );
}
