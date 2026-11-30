// Vérifie le script des dépenses fixes sur un foyer neuf.
import { PGlite } from "@electric-sql/pglite";
import { pgcrypto } from "@electric-sql/pglite/contrib/pgcrypto";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { beforeAll, describe, expect, it } from "vitest";

const OWNER = "00000000-0000-0000-0000-00000000000a";
const SEED = readFileSync(join(__dirname, "../seed/depenses-fixes.sql"), "utf8");

let db: PGlite;
let hid: string;

async function asOwner<T>(sql: string, params: unknown[] = []): Promise<T[]> {
  await db.exec(`set role authenticated; select set_config('request.jwt.claim.sub', '${OWNER}', false);`);
  try {
    return (await db.query<T>(sql, params)).rows;
  } finally {
    await db.exec(`reset role;`);
  }
}

describe("script des dépenses fixes", () => {
  beforeAll(async () => {
    db = new PGlite({ extensions: { pgcrypto } });
    await db.exec(`
      create schema auth;
      create table auth.users (id uuid primary key);
      create function auth.uid() returns uuid language sql stable as
        $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
      create role authenticated;
      grant usage on schema auth to authenticated;
      insert into auth.users values ('${OWNER}');
    `);
    await db.exec(readFileSync(join(__dirname, "../migrations/0001_init.sql"), "utf8"));
    await db.exec(`
      grant usage on schema public to authenticated;
      grant select, insert, update, delete on all tables in schema public to authenticated;
    `);
    const [row] = await asOwner<{ id: string }>(`select public.create_household('Maison', 'TH', 'EUR') as id`);
    hid = row.id;
    // Exécuté comme dans le SQL Editor de Supabase (administrateur, sans utilisateur connecté).
    await db.exec(SEED);
  });

  it("ajoute les 9 dépenses fixes pour 1922 € par mois", async () => {
    const rows = await db.query<{ n: number; total: string }>(
      `select count(*)::int as n, sum(amount)::text as total from recurrences where household_id = $1`,
      [hid],
    );
    expect(rows.rows[0].n).toBe(9);
    expect(Number(rows.rows[0].total)).toBe(1922);
  });

  it("rattache chaque dépense à un compte, une catégorie et au propriétaire", async () => {
    const rows = await db.query<{ n: number }>(
      `select count(*)::int as n from recurrences
       where household_id = $1 and (account_id is null or category_id is null or created_by <> $2 or paid_by <> $2)`,
      [hid, OWNER],
    );
    expect(rows.rows[0].n).toBe(0);
  });

  it("crée les opérations du mois à l'ouverture du site, converties en euros", async () => {
    const [{ n }] = await asOwner<{ n: number }>(`select public.generate_due_recurrences($1) as n`, [hid]);
    expect(n).toBe(9);
    const [{ total }] = await asOwner<{ total: string }>(
      `select sum(amount_reference)::text as total from transactions where household_id = $1`,
      [hid],
    );
    expect(Number(total)).toBe(1922);
  });

  it("refuse d'être exécuté deux fois", async () => {
    await expect(db.exec(SEED)).rejects.toThrow(/déjà été ajoutées/);
  });
});
