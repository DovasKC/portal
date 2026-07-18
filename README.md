# DKC Portal

Gemensam kodbas för DKC:s publika portal och administrationsgränssnitt.

## Status

Grundstrukturen för Supabase är skapad och driftsatt i projektet **DKC** i region `eu-west-1`.

- Supabase project ref: `pkimhahctxowvuqldrhf`
- Databasschema med innehåll, media, bokningsförfrågningar och behörigheter
- Row Level Security (RLS) aktiverat
- Ägaråtkomst för `erik.akervall@sdr.org`
- Storage-buckets: `dkc-public` och `dkc-private`
- Genererade TypeScript-typer ingår i repositoriet

## Struktur

```text
.
├── supabase/
│   └── migrations/       # Driftsatta SQL-migreringar
└── src/
    └── integrations/
        └── supabase/
            └── types.ts  # Genererade databastyper
```

## Lokal konfiguration

1. Kopiera `.env.example` till `.env.local`.
2. Lägg in projektets URL och publishable/anon key från Supabase Dashboard.
3. Lägg aldrig service-role-nyckeln eller andra hemligheter i Git.

## Databasändringar

Gör schemaändringar som nya migreringar i `supabase/migrations`. Ändra inte en migrering som redan har körts i produktion.

## Säkerhet

Alla tabeller i det publika schemat använder RLS. Kontrollera alltid nya tabeller och policies innan de driftsätts.
