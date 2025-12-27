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

// Charger les LIGNES
LOAD CSV WITH HEADERS FROM 'file:/routes.txt' 
AS row
CREATE (l:Line {
    id: row.route_id,
    name: row.route_long_name,
        type: CASE toInteger(row.route_type)
        WHEN 2 THEN 'Train'
        WHEN 3 THEN 'Bus'
        // Normalement uniquement 2 et 3
        ELSE 'Other'
    END
});

CREATE CONSTRAINT line_id_unique IF NOT EXISTS 
FOR (l:Line) REQUIRE l.id IS UNIQUE;

// Charger les CONNEXIONS

LOAD CSV WITH HEADERS FROM 'file:/connections.csv' AS row
MATCH (from:Station {id: row.id_gare1})
MATCH (to:Station {id: row.id_gare2})
CREATE (from)-[c:CONNECTED_TO {
    line_id: row.id_ligne,
    distance_km: toFloat(row.distance),
    travel_time_min: toInteger(row.travel_time),
    departure_time: toInteger(row.departure_time),
    arrival_time: toInteger(row.arrival_time)
}]->(to);

//CREATE INDEX connection_from_index IF NOT EXISTS 
//FOR ()-[c:CONNECTED_TO]-() ON c.from_stop;
//CREATE INDEX connection_to_index IF NOT EXISTS 
//FOR ()-[c:CONNECTED_TO]-() ON c.to_stop;

// Charger les CORRESPONDANCES

LOAD CSV WITH HEADERS FROM 'file:/correspondances.csv' AS row
MATCH (s:Station {id: row.id_gare})
MATCH (l:Line {id: row.id_ligne})
CREATE (s)-[:ON_LINE]->(l);

