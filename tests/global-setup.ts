import { seedTestData } from "./fixtures/seed";

export default async function globalSetup() {
  const connectionString =
    process.env.DATABASE_URL ??
    "postgresql://vanguard:vanguard@localhost:6732/vanguard";

  await seedTestData(connectionString);
}
