# ============================================================
# GTFS → Connexions structurelles (pour Neo4j / PostgreSQL)
# ============================================================

import pandas as pd
import numpy as np


# ------------------------------------------------------------
# 1. Chargement des fichiers GTFS
# ------------------------------------------------------------

def load_gtfs():
    """Charge les fichiers GTFS nécessaires."""
    st_df = pd.read_csv('stop_times.txt')
    r_df = pd.read_csv('routes.txt')
    s_df = pd.read_csv('stops.txt')
    t_df = pd.read_csv('trips.txt')

    print(
        f"Fichiers chargés : "
        f"{len(st_df)} stop_times, "
        f"{len(r_df)} routes, "
        f"{len(s_df)} stops, "
        f"{len(t_df)} trips"
    )
    return st_df, r_df, s_df, t_df


# ------------------------------------------------------------
# 2. Enrichissement des stop_times (stops + trips + routes)
# ------------------------------------------------------------

def enrich_stop_times(st_df, s_df, t_df, r_df):
    """
    Joint stop_times avec :
    - stops (nom, coordonnées)
    - trips + routes (ligne, direction, headsign)
    """
    # Ajout des informations de station
    stdf = st_df.merge(
        s_df[['stop_id', 'stop_name', 'stop_lat', 'stop_lon']],
        on='stop_id',
        how='left'
    )

    # Ajout des informations de ligne / trip
    tdf = t_df.merge(
        r_df[['route_id', 'route_long_name', 'route_short_name']],
        on='route_id',
        how='left'
    )

    stdf = stdf.merge(
        tdf[['trip_id', 'route_id', 'direction_id',
             'route_long_name', 'route_short_name',
             'trip_short_name', 'trip_headsign']],
        on='trip_id',
        how='left'
    )

    # Conversion des types
    stdf['arrival_time'] = pd.to_timedelta(stdf['arrival_time'])
    stdf['departure_time'] = pd.to_timedelta(stdf['departure_time'])
    stdf['stop_sequence'] = pd.to_numeric(stdf['stop_sequence'], errors='coerce')

    # Nettoyage
    stdf = stdf.dropna(subset=['stop_sequence', 'route_id', 'direction_id'])

    return stdf


# ------------------------------------------------------------
# 3. Création des connexions par trip (arrêt → arrêt suivant)
# ------------------------------------------------------------

def build_trip_connections(stdf):
    """
    Pour chaque trip, construit les connexions entre
    deux arrêts consécutifs (selon stop_sequence).
    """
    stdf = stdf.sort_values(['trip_id', 'stop_sequence'])

    stdf['next_stop_id'] = stdf.groupby('trip_id')['stop_id'].shift(-1)
    stdf['next_stop_sequence'] = stdf.groupby('trip_id')['stop_sequence'].shift(-1)
    stdf['next_arrival'] = stdf.groupby('trip_id')['arrival_time'].shift(-1)

    return stdf.dropna(subset=['next_stop_id']).copy()


# ------------------------------------------------------------
# 4. Distance géographique (Haversine)
# ------------------------------------------------------------

def haversine(lat1, lon1, lat2, lon2):
    """Distance entre deux points GPS en kilomètres."""
    R = 6371.0
    phi1, phi2 = np.radians(lat1), np.radians(lat2)
    dphi = np.radians(lat2 - lat1)
    dlambda = np.radians(lon2 - lon1)

    a = (
        np.sin(dphi / 2) ** 2
        + np.cos(phi1) * np.cos(phi2) * np.sin(dlambda / 2) ** 2
    )
    return R * 2 * np.arctan2(np.sqrt(a), np.sqrt(1 - a))


def add_distances(connections, s_df):
    """Ajoute distance et temps de trajet aux connexions."""
    stop_coords = s_df.set_index('stop_id')[['stop_lat', 'stop_lon']].to_dict('index')

    for prefix, col in [('from', 'stop_id'), ('to', 'next_stop_id')]:
        connections[f'{prefix}_lat'] = connections[col].map(
            lambda x: stop_coords.get(x, {}).get('stop_lat')
        )
        connections[f'{prefix}_lon'] = connections[col].map(
            lambda x: stop_coords.get(x, {}).get('stop_lon')
        )

    connections['departure_sec'] = connections['departure_time'].dt.total_seconds().astype(int)
    connections['arrival_sec'] = connections['next_arrival'].dt.total_seconds().astype(int)

    connections['distance_km'] = haversine(
        connections['from_lat'], connections['from_lon'],
        connections['to_lat'], connections['to_lon']
    )

    connections['travel_time_min'] = (
        (connections['arrival_sec'] - connections['departure_sec']) / 60
    ).round().astype(int)

    return connections


# ------------------------------------------------------------
# 5. Normalisation du nom des trips
# ------------------------------------------------------------

def normalize_trip_name(row):
    """
    Préfère un nom lisible pour les trips :
    trip_headsign > trip_short_name > trip_id
    """
    for key in ['trip_headsign', 'trip_short_name']:
        val = row.get(key)
        if pd.notna(val) and str(val).strip():
            return str(val).strip()
    return row['trip_id']


# ------------------------------------------------------------
# 6. Export des connexions structurelles
# ------------------------------------------------------------

def export_connections(connections):
    """
    Exporte les connexions structurelles :
    - une seule arête par (gare1, gare2, ligne, sens, ordre)
    """
    df = connections[[
        'trip_id', 'route_id', 'direction_id',
        'stop_id', 'next_stop_id',
        'stop_sequence', 'next_stop_sequence',
        'departure_sec', 'arrival_sec',
        'distance_km', 'travel_time_min',
        'route_long_name',
        'trip_headsign', 'trip_short_name'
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

    df['trip_id'] = df.apply(normalize_trip_name, axis=1)

    # Déduplication structurelle
    dedupe_cols = ['id_gare1', 'id_gare2', 'id_ligne', 'direction_id', 'from_seq', 'to_seq']
    before = len(df)
    df = df.drop_duplicates(subset=dedupe_cols)
    after = len(df)

    df = df.sort_values(['id_ligne', 'direction_id', 'from_seq']).reset_index(drop=True)
    df.to_csv('connections.csv', index=False)

    print(f"✓ {after} connexions exportées ({before - after} doublons supprimés)")
    return df


# ------------------------------------------------------------
# 7. Correspondances station ↔ ligne
# ------------------------------------------------------------

def export_correspondances(stdf, s_df):
    """Construit les correspondances station-ligne."""
    stop_routes = stdf[['stop_id', 'route_id']].drop_duplicates()
    stop_routes['stop_norm'] = stop_routes['stop_id'].astype(str).str.split(':').str[-1]

    s_norm = s_df[['stop_id', 'stop_name']].copy()
    s_norm['stop_norm'] = s_norm['stop_id'].astype(str).str.split(':').str[-1]

    pairs = stop_routes.merge(
        s_norm[['stop_norm', 'stop_id', 'stop_name']],
        on='stop_norm',
        how='left'
    )

    pairs['id_gare'] = pairs['stop_id_y'].fillna(pairs['stop_id_x'])
    pairs = pairs[['id_gare', 'route_id', 'stop_name']] \
        .rename(columns={'route_id': 'id_ligne'}) \
        .drop_duplicates()

    pairs.to_csv('correspondances.csv', index=False)
    print(f"✓ {len(pairs)} correspondances exportées")


# ------------------------------------------------------------
# 8. Pipeline principal
# ------------------------------------------------------------

def main():
    st_df, r_df, s_df, t_df = load_gtfs()
    stdf = enrich_stop_times(st_df, s_df, t_df, r_df)
    connections = build_trip_connections(stdf)
    connections = add_distances(connections, s_df)
    export_connections(connections)
    export_correspondances(stdf, s_df)

    print("\nFichiers générés :")
    print("- connections.csv : graphe structurel ordonné")
    print("- correspondances.csv : stations ↔ lignes")


if __name__ == "__main__":
    main()
