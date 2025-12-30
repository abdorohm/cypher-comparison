-- Supprimer tous les noeuds existants
DROP SCHEMA IF EXISTS transport CASCADE;

-- Charger le schéma transport
CREATE SCHEMA transport;

-- Charger les GARES (équivalent Station nodes)
CREATE TABLE transport.stations (
    id VARCHAR(100) PRIMARY KEY,
    name VARCHAR(255),
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    zone_id VARCHAR(10)
);

-- Charger les LIGNES (équivalent Line nodes)
CREATE TABLE transport.lignes (
    id VARCHAR(100) PRIMARY KEY,
    short_name VARCHAR(50),
    name VARCHAR(255),
    type VARCHAR(20)
);

-- Charger les CONNEXIONS (équivalent CONNECTED_TO edges)
CREATE TABLE transport.connections (
    id SERIAL PRIMARY KEY,
    gare1_id VARCHAR(100),
    gare2_id VARCHAR(100),
    trip_id VARCHAR(100),
    ligne_id VARCHAR(100),
    direction_id INTEGER,
    distance_km DOUBLE PRECISION,
    travel_time_min INTEGER,
    departure_time INTEGER,
    arrival_time INTEGER,
    from_seq INTEGER,
    to_seq INTEGER
);

-- Correspondances station-ligne (équivalent ON_LINE)
CREATE TABLE transport.station_ligne (
    station_id VARCHAR(100),
    ligne_id VARCHAR(100),
    PRIMARY KEY (station_id, ligne_id)
);

-- Tables temporaires RAW
CREATE TABLE transport.stops_raw (
    stop_id TEXT, stop_code TEXT, stop_name TEXT, stop_desc TEXT,
    stop_lon DOUBLE PRECISION, stop_lat DOUBLE PRECISION, zone_id TEXT,
    stop_url TEXT, location_type TEXT, parent_station TEXT,
    stop_timezone TEXT, level_id TEXT, wheelchair_boarding TEXT, platform_code TEXT
);

CREATE TABLE transport.routes_raw (
    route_id TEXT, agency_id TEXT, route_short_name TEXT, route_long_name TEXT,
    route_desc TEXT, route_type INTEGER, route_url TEXT, route_color TEXT,
    route_text_color TEXT, route_sort_order TEXT
);

CREATE TABLE transport.correspondances_raw (
    id_gare TEXT, id_ligne TEXT, stop_name TEXT
);

CREATE TABLE transport.connections_raw (
    trip_id TEXT, id_ligne TEXT, direction_id INTEGER, id_gare1 TEXT, id_gare2 TEXT,
    from_seq DOUBLE PRECISION, to_seq DOUBLE PRECISION, departure_time INTEGER,
    arrival_time INTEGER, distance DOUBLE PRECISION, travel_time DOUBLE PRECISION,
    route_long_name TEXT, trip_headsign TEXT, trip_short_name TEXT
);

-- IMPORT CSV
\copy transport.stops_raw FROM 'stops.txt' CSV HEADER;
\copy transport.routes_raw FROM 'routes.txt' CSV HEADER;
\copy transport.correspondances_raw FROM 'correspondances.csv' CSV HEADER;
\copy transport.connections_raw FROM 'connections.csv' CSV HEADER;

-- Stations nettoyées
INSERT INTO transport.stations (id, name, latitude, longitude, zone_id)
SELECT stop_id, stop_name, stop_lat, stop_lon, zone_id
FROM transport.stops_raw
WHERE stop_lat IS NOT NULL AND stop_lon IS NOT NULL;

-- Lignes nettoyées avec typage
INSERT INTO transport.lignes (id, short_name, name, type)
SELECT route_id, route_short_name, route_long_name,
       CASE WHEN route_type = 2 THEN 'Train'
            WHEN route_type = 3 THEN 'Bus'
            WHEN route_type = 1 THEN 'Metro'
            WHEN route_type = 0 THEN 'Tram'
            ELSE 'Other' END
FROM transport.routes_raw;

-- Connexions avec TOUTES les propriétés
INSERT INTO transport.connections (
    trip_id, ligne_id, direction_id, gare1_id, gare2_id,
    from_seq, to_seq, departure_time, arrival_time, distance_km, travel_time_min
)
SELECT trip_id, id_ligne, direction_id, id_gare1, id_gare2,
       from_seq, to_seq, departure_time, arrival_time, distance, travel_time
FROM transport.connections_raw;

-- Correspondances
INSERT INTO transport.station_ligne (station_id, ligne_id)
SELECT DISTINCT id_gare, id_ligne
FROM transport.correspondances_raw
WHERE id_gare IS NOT NULL AND id_ligne IS NOT NULL;

-- Index pour les requêtes temporelles (équivalent Neo4j indexes)
CREATE INDEX idx_stations_name ON transport.stations(name);
CREATE INDEX idx_connections_gare1 ON transport.connections(gare1_id);
CREATE INDEX idx_connections_gare2 ON transport.connections(gare2_id);
CREATE INDEX idx_connections_ligne ON transport.connections(ligne_id);
CREATE INDEX idx_connections_distance ON transport.connections(distance_km);
CREATE INDEX idx_connections_time ON transport.connections(travel_time_min);
CREATE INDEX idx_connections_departure ON transport.connections(departure_time);
CREATE INDEX idx_connections_from_seq ON transport.connections(from_seq);

-- Vue chemins pour analyse graphe
CREATE VIEW transport.paths AS
SELECT c1.gare1_id AS start_id, c2.gare2_id AS end_id,
       COUNT(*) AS hops,
       SUM(c1.distance_km) AS total_distance,
       SUM(c1.travel_time_min) AS total_time
FROM transport.connections c1
JOIN transport.connections c2 ON c1.gare2_id = c2.gare1_id
GROUP BY c1.gare1_id, c2.gare2_id;

-- Nettoyage tables temporaires
DROP TABLE transport.stops_raw, transport.routes_raw,
         transport.correspondances_raw, transport.connections_raw;