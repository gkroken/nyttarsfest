# Festside

Statisk side i `docs/` (GitHub Pages) med påmelding, medbraktliste og ønsker lagret i Supabase.

- `supabase/oppsett.sql` lager tabeller og funksjonene siden bruker.
- `docs/oppsett.js` har adressen til Supabase-prosjektet og den offentlige nøkkelen (publishable key). Legg aldri inn en hemmelig nøkkel der.
- Tekst og adresse ligger i databasen, i `festdata.fest.info`, ikke i dette repoet. Endringer der vises på siden uten ny publisering.
- Tittel, dato og bildet `docs/forhandsvisning.png` ligger også fast i `docs/index.html`, til forhåndsvisning av lenken og visning uten kontakt med databasen. Endres datoen eller navnet, må de endres begge steder.
- Vertens lenke er sidens adresse med `#vert-<nøkkel>` bak. Nøkkelen står i `festdata.fest.vert_nokkel`.
