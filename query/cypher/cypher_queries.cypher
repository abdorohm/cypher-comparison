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
// CYPHER 5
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

EXPLAIN
CYPHER 25
MATCH (a:Station {name: "Gare du Nord"})
MATCH (b:Station {name: "Cité Universitaire"})
MATCH p = SHORTEST 1 (a)-[:CONNECTED_TO]->{1,10}(b)
RETURN p, [node IN nodes(p) | node.name] as gares;

// Ici, requête entre Gare du Nord et Cité U. -> la requête cypher 25 termine et voici le plan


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

// Création du graphe pondéré pour Dijkstra
CALL gds.graph.project(
  'stationsDijkstra',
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
  'stationsDijkstra',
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
CALL gds.graph.drop('stationsDijkstra');

// Création du graphe pondéré avec coordonnées pour A*

CALL gds.graph.project(
  'stationsAStar',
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
CALL gds.shortestPath.astar.stream('stationsAStar', {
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

CALL gds.graph.drop('stationsAStar');

// Yen's pour les k plus courts chemins

MATCH (start:Station {name: 'Gare du Nord'}),
      (end:Station {name: 'Montargis'})
CALL gds.shortestPath.yens.stream(
  'stationsDijkstra',
  {
    sourceNode: start,
    targetNode: end,
    k: 5,
    relationshipWeightProperty: 'travel_time_min'
  }
)
YIELD index, totalCost, nodeIds
RETURN
  index,
  totalCost,
  [nodeId IN nodeIds | gds.util.asNode(nodeId).name] AS path
ORDER BY index;


// Dijsktra :
MATCH (start:Station {name:'Gare du Nord'})
MATCH (end:Station {name:'Port Royal'})

MATCH p = (start)-[:CONNECTED_TO]->{1,5}(end)
WITH p,
     reduce(cost = 0, r IN relationships(p) | cost + r.travel_time_min) AS totalCost
ORDER BY totalCost
LIMIT 1
RETURN [n IN nodes(p) | n.name] AS path, totalCost


// VarLengthExpand(All) donc BFS unidirectionnel

MATCH (start:Station {name:'Gare du Nord'})
MATCH (end:Station {name:'Port Royal'})

MATCH p = (start)-[:CONNECTED_TO*1..5]->(end)
WITH p,
     reduce(cost = 0, r IN relationships(p) | cost + r.travel_time_min) AS totalCost
ORDER BY totalCost
LIMIT 1
RETURN [n IN nodes(p) | n.name] AS path, totalCost


// Algos de GDS implémentables en CYPHER 25

// Single Source Shortest Path
MATCH (s:Station {name:'Dreux'})
MATCH p = (s)-[:CONNECTED_TO]->{1,5}(t)
WITH t, 
     min(reduce(cost = 0, r IN relationships(p) | cost + r.travel_time_min)) AS travel_time
RETURN t.name, travel_time
ORDER BY travel_time;

MATCH (a:Station {name: "Dreux"})
CALL gds.allShortestPaths.dijkstra.stream(
  'stationsDijkstra',
  {
    sourceNode: a,
    relationshipWeightProperty: 'travel_time_min'
  }
)
YIELD targetNode, totalCost, nodeIds
RETURN
  targetNode,
  totalCost AS total_travel_time,
  [id IN nodeIds | gds.util.asNode(id).name] AS stations;

// Random Walk
MATCH p = 
(s:Station {name:'La Verrière'})-[:CONNECTED_TO]->{1,8}(n)
RETURN p, [node in nodes(p) | node.name] AS gares
ORDER BY rand()
LIMIT 1


MATCH (a:Station {name: "La Verrière"})
CALL gds.randomWalk.stream(
  'stationsDijkstra',
  {
    sourceNodes: [a],
    relationshipWeightProperty: 'travel_time_min',
    walkLength: 7
  }
)
YIELD nodeIds, path
RETURN
  path,
  [id IN nodeIds | gds.util.asNode(id).name] AS stations;


// Overlap Coefficient : Similarité entre deux noeuds avec la formule : | A inter B | / min(|A|, |B|)

MATCH (a:Station {zone:'1'})-[:CONNECTED_TO]-(n)
WITH a, collect(DISTINCT n) AS neighbors_a
MATCH (b:Station {zone:'1'})-[:CONNECTED_TO]-(m)
WHERE a <> b
WITH a, b,
     neighbors_a,
     collect(DISTINCT m) AS neighbors_b
WITH a, b,
     size([x IN neighbors_a WHERE x IN neighbors_b]) AS inter,
     size(neighbors_a) AS deg_a,
     size(neighbors_b) AS deg_b
WHERE inter > 0 AND deg_a > 0 AND deg_b > 0
RETURN
  a.name AS station_a,
  b.name AS station_b,
  1.0 * inter / CASE WHEN deg_a < deg_b THEN deg_a ELSE deg_b END
  AS overlapCoefficient
ORDER BY overlapCoefficient DESC
LIMIT 10;

MATCH (a:Station {name: "La Verrière"})
CALL gds.nodeSimilarity.stream(
  'stationsDijkstra',
  {
    similarityMetric : 'OVERLAP'
  }
)
YIELD node1, node2, similarity
RETURN gds.util.asNode(node1).name AS gare1,
gds.util.asNode(node2).name AS gare2, similarity
ORDER BY similarity DESC

// Jaccard

MATCH (a:Station {zone:'1'})-[:CONNECTED_TO]-(n)
WITH a, collect(DISTINCT n) AS neighbors_a
MATCH (b:Station {zone:'1'})-[:CONNECTED_TO]-(m)
WHERE a <> b
WITH a, b, neighbors_a, collect(DISTINCT m) AS neighbors_b
WITH a, b,
     size([x IN neighbors_a WHERE x IN neighbors_b]) AS inter,
     size(neighbors_a) AS deg_a,
     size(neighbors_b) AS deg_b
WHERE inter > 0
RETURN
  a.name AS station_a,
  b.name AS station_b,
  1.0 * inter / (deg_a + deg_b - inter) AS jaccard
ORDER BY jaccard DESC
LIMIT 10;


MATCH (a:Station {name: "La Verrière"})
CALL gds.nodeSimilarity.stream(
  'stationsDijkstra',
  {
    similarityMetric : 'JACCARD'
  }
)
YIELD node1, node2, similarity
RETURN gds.util.asNode(node1).name AS gare1,
gds.util.asNode(node2).name AS gare2, similarity
ORDER BY similarity DESC