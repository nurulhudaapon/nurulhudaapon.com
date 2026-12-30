-- `origin` is the arrival in the imported file, which finds the stop again after its dates are edited.
ALTER TABLE travel_stops ADD COLUMN origin INTEGER;
ALTER TABLE travel_stops ADD COLUMN edited INTEGER NOT NULL DEFAULT 0;
ALTER TABLE travel_stops ADD COLUMN deleted INTEGER NOT NULL DEFAULT 0;
UPDATE travel_stops SET origin = arrived_at WHERE source = 'google';
DROP INDEX travel_stops_imported;
CREATE UNIQUE INDEX travel_stops_origin ON travel_stops (origin);
