import { redirect } from 'next/navigation';

/**
 * Skautingové oddelenie bolo zrušené (DECISIONS S22, v0.2.12): stará adresa bezpečne presmeruje na Zázemie. Stránka nič nečíta ani nezapisuje;
 * stĺpec scouting_level v databáze zostáva nedotknutý a trh jazdcov či informácie o jazdcoch fungujú ďalej.
 */
export default function ScoutingPage(): never {
  redirect('/facilities');
}
