import Page from "@/components/ui/Page";

export type TechDashboardShowProps = {
  title: string;
  heading: string;
  description: string;
  tools_heading: string;
  empty_state: string;
};

export default function TechDashboardShow({
  heading,
  description,
  tools_heading: toolsHeading,
  empty_state: emptyState,
}: TechDashboardShowProps) {
  return (
    <Page
      title={heading}
      description={description}
      width="wide"
    >
      <section
        aria-labelledby="tech-tools-heading"
        className="flex flex-col gap-2 rounded-lg border border-line bg-surface p-5"
      >
        <h2
          id="tech-tools-heading"
          className="text-lg font-semibold text-fg"
        >
          {toolsHeading}
        </h2>
        <p className="text-base text-fg-muted">{emptyState}</p>
      </section>
    </Page>
  );
}
