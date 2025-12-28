# %% Import libraries
import pandas as pd
import numpy as np

# %% Charger les fichiers GTFS
st_df = pd.read_csv('stop_times.txt')
r_df = pd.read_csv('routes.txt')
s_df = pd.read_csv('stops.txt')
t_df = pd.read_csv('trips.txt')

print(f"Fichiers chargés : {len(st_df)} stop_times, {len(r_df)} routes, {len(s_df)} stops, {len(t_df)} trips")

# %% Joindre stop_times avec stops
new_stdf = st_df.merge(
    s_df[['stop_id', 'stop_name', 'stop_lat', 'stop_lon']],
    on='stop_id',
    how='left'
)

# %% Joindre avec trips/routes
new_tdf = t_df.merge(
    r_df[['route_id', 'route_long_name', 'route_short_name']],
    on='route_id',
    how='left'
)

new_stdf = new_stdf.merge(
    new_tdf[['route_id', 'trip_id', 'direction_id', 'route_long_name', 'route_short_name']],
    on='trip_id',
    how='left'
)

# %% Convertir en timedelta et nettoyer
new_stdf['arrival_time'] = pd.to_timedelta(new_stdf['arrival_time'])
new_stdf['departure_time'] = pd.to_timedelta(new_stdf['departure_time'])
new_stdf['stop_sequence'] = pd.to_numeric(new_stdf['stop_sequence'], errors='coerce')

# Supprimer les lignes avec NaN
new_stdf = new_stdf.dropna(subset=['stop_sequence', 'route_id', 'direction_id'])

# %% ===================================================================
# ÉTAPE CRUCIALE : Sélectionner UN seul trip par (route_id, direction_id)
# ===================================================================

# Compter le nombre d'arrêts par trip
trip_lengths = new_stdf.groupby('trip_id').size().reset_index(name='nb_stops')

# Joindre avec new_stdf
new_stdf = new_stdf.merge(trip_lengths, on='trip_id', how='left')

# Pour chaque (route_id, direction_id), prendre le trip avec le plus d'arrêts
# (= le trajet le plus complet de la ligne)
representative_trips = (
    new_stdf.groupby(['route_id', 'direction_id'])
    .apply(lambda x: x.nlargest(1, 'nb_stops')['trip_id'].iloc[0])
    .reset_index(name='selected_trip_id')
)

print(f"\n✓ {len(representative_trips)} trajets représentatifs sélectionnés")
print(representative_trips.head(10))

# Filtrer pour garder SEULEMENT ces trips
selected_stdf = new_stdf[
    new_stdf['trip_id'].isin(representative_trips['selected_trip_id'])
].copy()

print(f"✓ Filtré à {len(selected_stdf)} arrêts (au lieu de {len(new_stdf)})")

# %% Trier par trip et stop_sequence
selected_stdf = selected_stdf.sort_values(['trip_id', 'stop_sequence'])

# Calculer l'arrêt suivant DANS LE MÊME TRIP
selected_stdf['next_stop_id'] = selected_stdf.groupby('trip_id')['stop_id'].shift(-1)
selected_stdf['next_stop_sequence'] = selected_stdf.groupby('trip_id')['stop_sequence'].shift(-1)
selected_stdf['next_arrival'] = selected_stdf.groupby('trip_id')['arrival_time'].shift(-1)

# %% Fonction haversine
def haversine(lat1, lon1, lat2, lon2):
    R = 6371.0
    phi1 = np.radians(lat1)
    phi2 = np.radians(lat2)
    dphi = np.radians(lat2 - lat1)
    dlambda = np.radians(lon2 - lon1)
    a = np.sin(dphi / 2) ** 2 + np.cos(phi1) * np.cos(phi2) * np.sin(dlambda / 2) ** 2
    return R * 2 * np.arctan2(np.sqrt(a), np.sqrt(1 - a))

# %% Créer les connexions
trip_connections = selected_stdf.dropna(subset=['next_stop_id']).copy()

# Convertir en secondes
trip_connections['departure_sec'] = trip_connections['departure_time'].dt.total_seconds().astype(int)
trip_connections['arrival_sec'] = trip_connections['next_arrival'].dt.total_seconds().astype(int)

# Créer dictionnaire de lookup pour coordonnées
stop_coords = s_df.set_index('stop_id')[['stop_lat', 'stop_lon']].to_dict('index')

# Ajouter coordonnées
trip_connections['from_lat'] = trip_connections['stop_id'].map(
    lambda x: stop_coords.get(x, {}).get('stop_lat')
)
trip_connections['from_lon'] = trip_connections['stop_id'].map(
    lambda x: stop_coords.get(x, {}).get('stop_lon')
)
trip_connections['to_lat'] = trip_connections['next_stop_id'].map(
    lambda x: stop_coords.get(x, {}).get('stop_lat')
)
trip_connections['to_lon'] = trip_connections['next_stop_id'].map(
    lambda x: stop_coords.get(x, {}).get('stop_lon')
)

# Calculer distance
trip_connections['distance_km'] = haversine(
    trip_connections['from_lat'], trip_connections['from_lon'],
    trip_connections['to_lat'], trip_connections['to_lon']
)

trip_connections['travel_time_min'] = (
    (trip_connections['arrival_sec'] - trip_connections['departure_sec']) / 60
).round().astype(int)

# %% Vérification : pas de boucles dans un même trip
print("\n=== Vérification des boucles ===")
for trip_id in trip_connections['trip_id'].unique()[:5]:  # Vérifier les 5 premiers
    trip_data = trip_connections[trip_connections['trip_id'] == trip_id]
    stations = list(trip_data['stop_id']) + [trip_data.iloc[-1]['next_stop_id']]
    sequences = list(trip_data['stop_sequence']) + [trip_data.iloc[-1]['next_stop_sequence']]
    
    # Vérifier que stop_sequence est strictement croissant
    is_increasing = all(sequences[i] < sequences[i+1] for i in range(len(sequences)-1))
    
    # Vérifier qu'il n'y a pas de station répétée
    has_duplicates = len(stations) != len(set(stations))
    
    route_name = trip_data.iloc[0]['route_long_name']
    direction = trip_data.iloc[0]['direction_id']
    
    print(f"Trip {trip_id} ({route_name}, dir={direction}):")
    print(f"  - Séquences croissantes: {is_increasing}")
    print(f"  - Pas de doublons: {not has_duplicates}")
    print(f"  - Nombre d'arrêts: {len(stations)}")

# %% Export final avec stop_sequence comme ordre
trip_export = trip_connections[[
    'trip_id', 'route_id', 'direction_id',
    'stop_id', 'next_stop_id', 
    'stop_sequence', 'next_stop_sequence',
    'departure_sec', 'arrival_sec',
    'distance_km', 'travel_time_min',
    'route_long_name'
]].rename(columns={
    'stop_id': 'id_gare1',
    'next_stop_id': 'id_gare2',
    'route_id': 'id_ligne',
    'stop_sequence': 'from_seq',
    'next_stop_sequence': 'to_seq',
    'departure_sec': 'departure_time',
    'arrival_sec': 'arrival_time',
    'distance_km': 'distance',
    'travel_time_min': 'travel_time'
})

trip_export.to_csv('connections.csv', index=False)
print(f"\n✓ {len(trip_export)} connexions exportées (un train par ligne/direction)")

# %% Statistiques par ligne
print("\n=== Statistiques par ligne ===")
stats = trip_export.groupby(['id_ligne', 'direction_id']).agg({
    'id_gare1': 'count',
    'route_long_name': 'first'
}).rename(columns={'id_gare1': 'nb_connections'}).reset_index()

print(stats.sort_values('nb_connections', ascending=False).head(10))

# %% Vérifier l'ordre croissant
print("\n=== Vérification ordre croissant ===")
order_check = trip_export.groupby(['trip_id']).apply(
    lambda x: (x['from_seq'] < x['to_seq']).all() and 
              (x['from_seq'].is_monotonic_increasing)
).reset_index(name='ordre_croissant')

print(f"Trips avec ordre croissant: {order_check['ordre_croissant'].sum()} / {len(order_check)}")

if not order_check['ordre_croissant'].all():
    print("\n⚠️ ATTENTION : Certains trips n'ont pas d'ordre croissant !")
    problematic = order_check[~order_check['ordre_croissant']]
    print(problematic)

# %% Générer correspondances (station -> ligne)
# Utiliser TOUS les arrêts (pas juste les trips sélectionnés) pour les correspondances
stop_routes = new_stdf[['stop_id', 'route_id']].dropna().drop_duplicates().copy()
stop_routes['stop_norm'] = stop_routes['stop_id'].astype(str).str.split(':').str[-1]
s_norm = s_df[['stop_id','stop_name']].copy()
s_norm['stop_norm'] = s_norm['stop_id'].astype(str).str.split(':').str[-1]
pairs = stop_routes.merge(s_norm[['stop_norm','stop_id','stop_name']], on='stop_norm', how='left')
pairs['id_gare'] = pairs['stop_id_y'].fillna(pairs['stop_id_x'])
pairs = pairs[['id_gare','route_id','stop_name']].drop_duplicates()
pairs = pairs.rename(columns={'route_id': 'id_ligne'})
pairs.to_csv('correspondances.csv', index=False)
print(f"\n✓ {len(pairs)} correspondances exportées")

print("\n=== Fichiers générés ===")
print("1. connections.csv : un train par ligne/direction avec ordre croissant")
print("2. correspondances.csv : relations station-ligne")
print("\n💡 Dans Neo4j, tu peux filtrer par direction_id si besoin")