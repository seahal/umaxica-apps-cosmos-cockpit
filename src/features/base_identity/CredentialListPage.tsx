import ButtonLink from "@/components/ui/ButtonLink";
import Page from "@/components/ui/Page";
import Table from "@/components/ui/Table";
import TextLink from "@/components/ui/TextLink";

type Destination = { label: string; href: string };

type Props = {
  title: string;
  description: string;
  back_link: Destination;
  add_link?: Destination;
  add_unavailable_message?: string;
  columns: string[];
  rows: { key: string; href: string | null; cells: string[] }[];
  empty_message: string;
};

export default function CredentialListPage({
  title,
  description,
  back_link: backLink,
  add_link: addLink,
  add_unavailable_message: addUnavailableMessage,
  columns,
  rows,
  empty_message: emptyMessage,
}: Props) {
  return (
    <Page
      title={title}
      description={description}
      up={backLink}
      width="wide"
    >
      {addLink ? (
        <div>
          <ButtonLink href={addLink.href}>{addLink.label}</ButtonLink>
        </div>
      ) : (
        <p className="text-fg-muted">{addUnavailableMessage}</p>
      )}
      <Table label={title}>
        <thead>
          <tr>
            {columns.map((column) => (
              <th
                key={column}
                scope="col"
              >
                {column}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={row.key}>
              {row.cells.map((cell, index) => (
                <td key={columns[index]}>
                  {index === 0 && row.href ? <TextLink href={row.href}>{cell}</TextLink> : cell}
                </td>
              ))}
            </tr>
          ))}
          {rows.length === 0 ? (
            <tr>
              <td colSpan={columns.length}>{emptyMessage}</td>
            </tr>
          ) : null}
        </tbody>
      </Table>
    </Page>
  );
}
