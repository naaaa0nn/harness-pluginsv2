import { Client, Pool, PoolClient } from "pg";
import { format } from "node:util";

export async function catalog(db: Pool, id: string, order: string) {
  // ruleid: typescript-postgresql-dynamic-sql
  await db.query("SELECT name FROM profiles WHERE id = " + id);

  const query = `SELECT name FROM profiles ORDER BY ${order}`;
  // ruleid: typescript-postgresql-dynamic-sql
  await db.query({ text: query, values: [] });

  // ok: typescript-postgresql-dynamic-sql
  await db.query("SELECT name FROM profiles WHERE id = $1", [id]);

  const fixed = order === "recent"
    ? "SELECT name FROM profiles ORDER BY created_at DESC"
    : "SELECT name FROM profiles ORDER BY name ASC";
  // ok: typescript-postgresql-dynamic-sql
  await db.query({ text: fixed });
}

export function sqlClient(client: Client, leased: PoolClient, order: string) {
  // ruleid: typescript-postgresql-dynamic-sql
  client.query(format("SELECT name FROM profiles ORDER BY %s", order));

  // todoruleid: typescript-postgresql-dynamic-sql
  leased.query(["SELECT name FROM profiles ORDER BY ", order].join(""));
}
