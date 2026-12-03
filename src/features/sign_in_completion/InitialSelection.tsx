import { Fragment, useState, type SubmitEvent } from "react";

import Button from "@/components/ui/Button";
import Card from "@/components/ui/Card";
import type { SelectionDetail } from "@/features/sign_in_completion/SelectionDetails";

type SelectionFields = {
  persona_public_id: string;
  organization_public_id: string;
  organization_unit_public_id: string;
  avatar_public_id?: string;
};

export type InitialSelectionProps = {
  candidates: {
    key: string;
    fields: SelectionFields;
    details: SelectionDetail[];
  }[];
  empty_message: string;
  selection_label: string;
  bootstrap?: { action: string; label: string } | null;
};

export default function InitialSelection({
  candidates,
  empty_message: emptyMessage,
  selection_label: selectionLabel,
  bootstrap,
  busy,
  submitLabel,
  onSelection,
  onBootstrap,
}: InitialSelectionProps & {
  busy: boolean;
  submitLabel: string;
  onSelection: (choice: SelectionFields) => void;
  onBootstrap: (action: string) => void;
}) {
  const [candidateKey, setCandidateKey] = useState("");
  const candidate = candidates.find(({ key }) => key === candidateKey);

  const submit = (event: SubmitEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (candidate) {
      onSelection(candidate.fields);
    }
  };

  if (candidates.length === 0) {
    return (
      <Card>
        <p className="text-base text-fg-muted">{emptyMessage}</p>
        {bootstrap ? (
          <div>
            <Button
              type="button"
              isDisabled={busy}
              onPress={() => onBootstrap(bootstrap.action)}
            >
              {bootstrap.label}
            </Button>
          </div>
        ) : null}
      </Card>
    );
  }

  return (
    <form
      className="flex flex-col items-start gap-4"
      onSubmit={submit}
    >
      <fieldset
        className="flex w-full flex-col gap-3"
        disabled={busy}
      >
        <legend className="mb-2 text-base font-medium text-fg">{selectionLabel}</legend>
        {candidates.map(({ key, details }) => (
          <label
            key={key}
            className="flex cursor-pointer items-start gap-3 rounded-lg border border-line bg-surface p-4 text-base text-fg"
          >
            <input
              type="radio"
              name="selection"
              aria-label={details.map(({ label, value }) => `${label} ${value}`).join(", ")}
              value={key}
              checked={key === candidateKey}
              onChange={() => setCandidateKey(key)}
              required
            />
            <span className="grid min-w-0 grid-cols-[minmax(0,auto)_minmax(0,1fr)] gap-x-4 gap-y-1">
              {details.map(({ label, value }) => (
                <Fragment key={label}>
                  <span className="font-medium">{label}</span>
                  <span className="wrap-anywhere text-fg-muted">{value}</span>
                </Fragment>
              ))}
            </span>
          </label>
        ))}
      </fieldset>
      <Button
        type="submit"
        isDisabled={busy || !candidate}
      >
        {submitLabel}
      </Button>
    </form>
  );
}
