// -----------------------------------------
// PROPRIETE ARETE CROISSANTE
// -----------------------------------------

// Les chemins où from_seq est dans l'ordre croissant --> pas de boucles

CYPHER 25
MATCH p = (()-[c:CONNECTED_TO]->()){10}
WHERE allReduce(
  acc = {ok: true, last: null},
  r IN c |
    {ok: acc.ok AND (acc.last IS NULL OR acc.last < r.from_seq), 
     last: r.from_seq},
  acc.ok
)
RETURN [node IN nodes(p) | node.name] AS gares
LIMIT 20

// Note: à partir de longueur 8 la requête prend du temps
MATCH p = (()-[c:CONNECTED_TO]->()){8}
WHERE NOT EXISTS {
  UNWIND range(0, size(c)-2) AS i
  WITH i WHERE c[i].from_seq >= c[i+1].from_seq
  RETURN 1
}
RETURN [node IN nodes(p) | node.name] AS gares, p, 
[r in relationships(p) | r.from_seq] AS from_seqs
LIMIT 20

// -----------------------------------------
// QUANTIFIED PATH PATTERN
// -----------------------------------------

// Requête avec QPP: Séquence de 4 à 6 gares de zone 5
MATCH p = ((:Station {zone: '5'})
          -[c:CONNECTED_TO]->
          (:Station {zone: '5'}))
          {3,5}
WHERE c[0].from_seq < c[1].from_seq < c[2].from_seq
RETURN [node IN nodes(p) | node.name] AS itinéraire
LIMIT 10

// Requête sans QPP: difficile car union des longueurs 3, 4 et 5

// Longueur 3
MATCH (a3:Station {zone: '5'})
      -[r13:CONNECTED_TO]->(b3:Station {zone: '5'})
      -[r23:CONNECTED_TO]->(c3:Station {zone: '5'})
      -[r33:CONNECTED_TO]->(d3:Station {zone: '5'})
WHERE r13.from_seq < r23.from_seq < r33.from_seq
RETURN [a3.name, b3.name, c3.name, d3.name] AS itinéraire,
       [r13.from_seq, r23.from_seq, r33.from_seq] AS séquences,
       3 AS longueur

UNION ALL

// Longueur 4  
MATCH (a4:Station {zone: '5'})
      -[r14:CONNECTED_TO]->(b4:Station {zone: '5'})
      -[r24:CONNECTED_TO]->(c4:Station {zone: '5'})
      -[r34:CONNECTED_TO]->(d4:Station {zone: '5'})
      -[r44:CONNECTED_TO]->(e4:Station {zone: '5'})
WHERE r14.from_seq < r24.from_seq < r34.from_seq < r44.from_seq
RETURN [a4.name, b4.name, c4.name, d4.name, e4.name] AS itinéraire,
       [r14.from_seq, r24.from_seq, r34.from_seq, r44.from_seq] AS séquences,
       4 AS longueur

UNION ALL

// Longueur 5
MATCH (a5:Station {zone: '5'})
      -[r15:CONNECTED_TO]->(b5:Station {zone: '5'})
      -[r25:CONNECTED_TO]->(c5:Station {zone: '5'})
      -[r35:CONNECTED_TO]->(d5:Station {zone: '5'})
      -[r45:CONNECTED_TO]->(e5:Station {zone: '5'})
      -[r55:CONNECTED_TO]->(f5:Station {zone: '5'})
WHERE r15.from_seq < r25.from_seq < r35.from_seq < r45.from_seq < r55.from_seq
RETURN [a5.name, b5.name, c5.name, d5.name, e5.name, f5.name] AS itinéraire,
       [r15.from_seq, r25.from_seq, r35.from_seq, r45.from_seq, r55.from_seq] AS séquences,
       5 AS longueur

ORDER BY longueur
LIMIT 10

// -----------------------------------------
// PLUS COURTS CHEMINS
// -----------------------------------------

// GDS
// Trajet avec le moins de gares entre Gare du Nord et Cergy le Haut
MATCH (a:Station {name: "Gare du Nord"})
MATCH (b:Station {name: "Cergy le Haut"})
MATCH p = shortestPath((a)-[:CONNECTED_TO*]->(b))
RETURN p, [node IN nodes(p) | node.name]

// EXPLAIN : +ShortestPath | p = (a)-[CONNECTED_TO*]->(b)
// BFS Directionnel : partance des deux noeuds et arrêt lorsque les chemins se rencontrent



// CYPHER 25: Très lent
MATCH (a:Station {name: "Gare du Nord"})
MATCH (b:Station {name: "Cergy le Haut"})
MATCH p = SHORTEST 1 (a)-[:CONNECTED_TO]->+(b)
RETURN p;

// EXPLAIN : StatefulShortestPath(All, Trail):
// - All signifie que tous les plus courts chemins seront explorés
// - Trail signifie uniquement trail semantic : possibles passages sur un même noeud
// Donc BFS unidirectionnel


// GDS NON PONDERATION: Utilisation de Dijkstra avec poids = 1
CALL gds.graph.project(
  'stationsGraph',
  'Station',
  {
    CONNECTED_TO: {
      orientation: 'NATURAL'
    }
  }
);

MATCH (a:Station {name: "Gare du Nord"})
MATCH (b:Station {name: "Cergy le Haut"})
CALL gds.shortestPath.dijkstra.stream(
  'stationsGraph',
  {
    sourceNode: a,
    targetNodes: [b],
    relationshipWeightProperty: null
  }
)
YIELD totalCost, nodeIds
RETURN
  [id IN nodeIds | gds.util.asNode(id).name] AS stations, size(nodeIds) - 1 as nb_gares, totalCost;

// GDS AVEC PONDERATION: CYPHER 5 et 25 TROP LENTS

// Création du graphe pondéré
CALL gds.graph.project(
  'stationsWeighted',
  'Station',
  {
    CONNECTED_TO: {
      properties: 'travel_time_min'
    }
  }
);

MATCH (a:Station {name: "Gare du Nord"})
MATCH (b:Station {name: "Cergy le Haut"})
CALL gds.shortestPath.dijkstra.stream(
  'stationsWeighted',
  {
    sourceNode: a,
    targetNode: b,
    relationshipWeightProperty: 'travel_time_min'
  }
)
YIELD totalCost, nodeIds
RETURN
  totalCost AS total_travel_time,
  [id IN nodeIds | gds.util.asNode(id).name] AS stations;


// Suppression des deux projections

CALL gds.graph.drop('stationsGraph');
CALL gds.graph.drop('stationsWeighted');

// Création du graphe pondéré avec coordonnées pour A*

CALL gds.graph.project(
  'stationsWeighted',
  {
    Station: {
      label: 'Station',
      properties: {
        latitude: {property: 'latitude'},
        longitude: {property: 'longitude'}
      }
    }
  },
  {
    CONNECTED_TO: {
      type: 'CONNECTED_TO',
      orientation: 'NATURAL',
      properties: {
        travel_time_min: {property: 'travel_time_min', defaultValue: 1.0},
        distance_km: {property: 'distance_km', defaultValue: 1.0}
      }
    }
  }
)
YIELD graphName, nodeCount, relationshipCount, projectMillis
RETURN graphName, nodeCount, relationshipCount;


MATCH (a:Station {name: 'Gare du Nord'})
MATCH (b:Station {name: 'Cergy le Haut'})
CALL gds.shortestPath.astar.stream('stationsWeighted', {
  sourceNode: id(a),
  targetNode: id(b),
  latitudeProperty: 'latitude',
  longitudeProperty: 'longitude',
  relationshipWeightProperty: 'travel_time_min'
})
YIELD totalCost, nodeIds, costs
RETURN [nodeId IN nodeIds | gds.util.asNode(nodeId).name] AS chemin,
       totalCost AS durée_minutes,
       size(nodeIds) - 1 AS segments,
       [cost IN costs | cost] AS coûts_cumulatifs;

CALL gds.graph.drop('stationsWeighted');