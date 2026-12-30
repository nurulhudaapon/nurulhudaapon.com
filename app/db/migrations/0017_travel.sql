-- Stops shown on /admin/travel. Times are wall-clock seconds at the place.
CREATE TABLE IF NOT EXISTS travel_stops (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL DEFAULT 'manual',
  place TEXT NOT NULL,
  country TEXT NOT NULL DEFAULT '',
  lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
  arrived_at INTEGER NOT NULL,
  left_at INTEGER NOT NULL,
  mode TEXT NOT NULL DEFAULT 'auto',
  route TEXT NOT NULL DEFAULT '',
  home INTEGER NOT NULL DEFAULT 0,
  hidden INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS travel_stops_arrived ON travel_stops (arrived_at);
CREATE UNIQUE INDEX IF NOT EXISTS travel_stops_imported ON travel_stops (arrived_at) WHERE source = 'google';
