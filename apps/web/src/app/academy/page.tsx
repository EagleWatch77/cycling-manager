import { AcademyPage } from '@/components/academy/AcademyPage';

/** Academy home (the existing /academy address). The other pages: /academy/juniors, /races, /calendar, /talents. */
export default function Page({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  return <AcademyPage page="home" searchParams={searchParams} />;
}
