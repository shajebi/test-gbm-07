import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
import * as schema from "./schema";

const connectionString = process.env.DATABASE_URL!;

// max:1 prevents connection pool exhaustion in serverless context
const client = postgres(connectionString, { max: 1 });

export const db = drizzle(client, { schema });
