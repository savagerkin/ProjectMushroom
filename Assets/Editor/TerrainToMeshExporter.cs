using UnityEngine;
using UnityEditor;
using System.Collections.Generic;

public static class TerrainMeshExporter
{
    // 1) Üst menü: GameObject → Export Terrain To Mesh
    [MenuItem("GameObject/Export Terrain To Mesh", false, 20)]
    static void ExportTerrainFromGameObject()
    {
        Export(Selection.activeGameObject?.GetComponent<Terrain>());
    }

    // 2) Sağ-tık menüsü: Inspector’daki Terrain component başlığına sağ tıklayınca çıkacak
    [MenuItem("CONTEXT/Terrain/Export Terrain To Mesh", false, 150)]
    static void ExportTerrainFromContext(MenuCommand cmd)
    {
        var terrain = cmd.context as Terrain;
        Export(terrain);
    }

    static void Export(Terrain terrain)
    {
        if (terrain == null)
        {
            Debug.LogError("Lütfen önce bir Terrain seçin!");
            return;
        }

        var data = terrain.terrainData;
        int w = data.heightmapResolution, h = data.heightmapResolution;
        float[,] heights = data.GetHeights(0, 0, w, h);

        var verts = new Vector3[w*h];
        var uvs   = new Vector2[w*h];
        var tris  = new List<int>( (w-1)*(h-1)*6 );

        for (int y = 0; y < h; y++)
        for (int x = 0; x < w; x++)
        {
            int i = x + y*w;
            float Y = heights[y,x] * data.size.y;
            verts[i] = terrain.transform.position + new Vector3(
                x/(float)(w-1)*data.size.x, Y,
                y/(float)(h-1)*data.size.z
            );
            uvs[i] = new Vector2(x/(float)(w-1), y/(float)(h-1));
        }

        for (int y = 0; y < h-1; y++)
        for (int x = 0; x < w-1; x++)
        {
            int i = x + y*w;
            tris.AddRange(new[]{ i, i+w, i+w+1, i, i+w+1, i+1 });
        }

        var mesh = new Mesh {
            indexFormat = UnityEngine.Rendering.IndexFormat.UInt32,
            vertices = verts,
            uv = uvs,
            triangles = tris.ToArray()
        };
        mesh.RecalculateNormals();
        mesh.RecalculateBounds();

        string path = "Assets/TerrainMesh.asset";
        AssetDatabase.CreateAsset(mesh, path);
        AssetDatabase.SaveAssets();
        Debug.Log($"Terrain mesh olarak dışa aktarıldı: {path}");
    }
}