namespace Prometheus.Simulation;

/// <summary>The terrain grid and movement across it. Knows nothing about units.</summary>
public sealed class Map
{
    private readonly Dictionary<Tile, Terrain> _terrain = [];

    public Map(Pack pack)
    {
        for (var row = 0; row < pack.Grid.Count; row++)
            for (var column = 0; column < pack.Grid[row].Length; column++)
            {
                var symbol = pack.Grid[row][column].ToString();
                _terrain[new Tile(column, row)] = pack.Terrain.TryGetValue(symbol, out var terrain)
                    ? terrain
                    : throw new InvalidDataException($"Grid symbol '{symbol}' at {column},{row} has no terrain.");
            }
    }

    /// <summary>The terrain at a tile, or null off the map.</summary>
    public Terrain? At(Tile tile) => _terrain.GetValueOrDefault(tile);

    /// <summary>Cheapest movement cost from a tile to every tile it can get to, including itself at 0.</summary>
    public Dictionary<Tile, int> CostsFrom(Tile start, int limit = int.MaxValue, Func<Tile, bool>? blocked = null)
    {
        var costs = new Dictionary<Tile, int>();
        var queue = new PriorityQueue<Tile, int>();
        queue.Enqueue(start, 0);
        while (queue.TryDequeue(out var tile, out var cost))
        {
            if (!costs.TryAdd(tile, cost)) continue;
            foreach (var next in Neighbours(tile))
                if (!costs.ContainsKey(next)
                    && At(next)?.Cost is { } step
                    && step <= limit - cost
                    && blocked?.Invoke(next) != true)
                    queue.Enqueue(next, cost + step);
        }
        return costs;
    }

    /// <summary>A cheapest route including both ends. If there is none, just the two ends.</summary>
    public IReadOnlyList<Tile> PathTo(Tile start, Tile end, Func<Tile, bool>? blocked = null)
    {
        if (start == end) return [end];
        var costs = CostsFrom(start, blocked: blocked);
        if (!costs.ContainsKey(end)) return [start, end];
        List<Tile> path = [end];
        while (path[^1] != start)
        {
            var before = costs[path[^1]] - At(path[^1])!.Cost!.Value;
            // Entering a tile costs the same from every side, so any neighbour reached that cheaply is on a best route.
            var on = Neighbours(path[^1]).Where(next => costs.GetValueOrDefault(next, -1) == before && !path.Contains(next)).ToList();
            if (on.Count == 0) return [start, end]; // Terrain that costs nothing can lead this into a dead end.
            path.Add(on[0]);
        }
        path.Reverse();
        return path;
    }

    private static Tile[] Neighbours(Tile tile) =>
    [
        tile with { Row = tile.Row - 1 }, tile with { Column = tile.Column - 1 },
        tile with { Column = tile.Column + 1 }, tile with { Row = tile.Row + 1 },
    ];
}
