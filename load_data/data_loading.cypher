// Supprimer tous les noeuds existants
MATCH (n)
DETACH DELETE n;

// Charger les GARES
LOAD CSV WITH HEADERS FROM 'file:/stops.txt'
AS l
CREATE (s:Station {
    id: l.stop_id,
    name: l.stop_name,
    zone: l.zone_id,
    latitude: toFloat(l.stop_lat),
    longitude: toFloat(l.stop_lon)
});

CREATE CONSTRAINT station_id_unique IF NOT EXISTS 
FOR (s:Station) REQUIRE s.id IS UNIQUE;

CREATE INDEX station_name_index IF NOT EXISTS 
FOR (s:Station) ON s.name;

CREATE INDEX station_zone_index IF NOT EXISTS 
FOR (s:Station) ON s.zone;

// Charger les LIGNES
LOAD CSV WITH HEADERS FROM 'file:/routes.txt' 
AS row
CREATE (l:Line {
    id: row.route_id,
    name: row.route_long_name,
    short_name: row.route_short_name,
    type: CASE toInteger(row.route_type)
        WHEN 2 THEN 'Train'
        WHEN 3 THEN 'Bus'
        ELSE 'Other'
    END
});

CREATE CONSTRAINT line_id_unique IF NOT EXISTS 
FOR (l:Line) REQUIRE l.id IS UNIQUE;

CREATE INDEX line_type_index IF NOT EXISTS 
FOR (l:Line) ON l.type;

// Charger les CONNEXIONS avec TOUTES les propriétés
LOAD CSV WITH HEADERS FROM 'file:/connections.csv' AS row
MATCH (from:Station {id: row.id_gare1})
MATCH (to:Station {id: row.id_gare2})
CREATE (from)-[:CONNECTED_TO {
    trip_id: row.trip_id,
    line_id: row.id_ligne,
    direction_id: toInteger(row.direction_id),
    distance_km: toFloat(row.distance),
    travel_time_min: toInteger(row.travel_time),
    departure_time: toInteger(row.departure_time),
    arrival_time: toInteger(row.arrival_time),
    from_seq: toInteger(row.from_seq),
    to_seq: toInteger(row.to_seq)
}]->(to);

// Index pour les requêtes temporelles
CREATE INDEX departure_time_index IF NOT EXISTS 
FOR ()-[c:CONNECTED_TO]-() ON c.departure_time;

CREATE INDEX arrival_time_index IF NOT EXISTS 
FOR ()-[c:CONNECTED_TO]-() ON c.arrival_time;

// Index pour les requêtes par ligne
CREATE INDEX connection_line_index IF NOT EXISTS 
FOR ()-[c:CONNECTED_TO]-() ON c.line_id;

// Index pour les séquences (ordre)
CREATE INDEX from_seq_index IF NOT EXISTS 
FOR ()-[c:CONNECTED_TO]-() ON c.from_seq;

// Charger les CORRESPONDANCES
LOAD CSV WITH HEADERS FROM 'file:/correspondances.csv' AS row
MATCH (s:Station {id: row.id_gare})
MATCH (l:Line {id: row.id_ligne})
CREATE (s)-[:ON_LINE]->(l);