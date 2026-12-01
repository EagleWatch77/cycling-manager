import { AcademyPage } from '@/components/academy/AcademyPage';

export default function Page({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  return <AcademyPage page="calendar" searchParams={searchParams} />;
}
