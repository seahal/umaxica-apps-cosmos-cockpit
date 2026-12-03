import { Fragment } from "react";

export type SelectionDetail = {
  label: string;
  value: string;
};

export default function SelectionDetails({ details }: { details: SelectionDetail[] }) {
  return (
    <dl className="grid grid-cols-[minmax(0,auto)_minmax(0,1fr)] gap-x-4 gap-y-1">
      {details.map(({ label, value }) => (
        <Fragment key={label}>
          <dt className="font-medium">{label}</dt>
          <dd className="wrap-anywhere text-fg-muted">{value}</dd>
        </Fragment>
      ))}
    </dl>
  );
}
