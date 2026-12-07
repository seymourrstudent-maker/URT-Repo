"""Convert a STEP file to a Wavefront OBJ for Godot: millimetres -> metres, CAD Z-up -> Godot Y-up.
Usage: python step2obj.py <in.step> <out.obj> [linear_deflection_mm]"""
import sys
from OCP.STEPControl import STEPControl_Reader
from OCP.BRepMesh import BRepMesh_IncrementalMesh
from OCP.TopExp import TopExp_Explorer
from OCP.TopAbs import TopAbs_FACE, TopAbs_REVERSED
from OCP.BRep import BRep_Tool
from OCP.TopLoc import TopLoc_Location
from OCP.TopoDS import TopoDS

src, out = sys.argv[1], sys.argv[2]
defl = float(sys.argv[3]) if len(sys.argv) > 3 else 0.5
r = STEPControl_Reader()
if r.ReadFile(src) != 1:
    sys.exit("could not read " + src)
r.TransferRoots(); shape = r.OneShape()
BRepMesh_IncrementalMesh(shape, defl, False, 0.3, True)
verts, faces = [], []
ex = TopExp_Explorer(shape, TopAbs_FACE)
while ex.More():
    f = TopoDS.Face_s(ex.Current()); loc = TopLoc_Location()
    t = BRep_Tool.Triangulation_s(f, loc)
    if t is not None:
        tr = loc.Transformation(); base = len(verts)
        for i in range(1, t.NbNodes() + 1):
            p = t.Node(i).Transformed(tr)
            verts.append((p.X() / 1000, p.Z() / 1000, -p.Y() / 1000))  # mm Z-up -> m Y-up
        rev = f.Orientation() == TopAbs_REVERSED
        for i in range(1, t.NbTriangles() + 1):
            a, b, c = t.Triangle(i).Get()
            faces.append((base + a, base + c, base + b) if rev else (base + a, base + b, base + c))
    ex.Next()
with open(out, "w") as fh:
    fh.write(f"# from {src.replace(chr(92), '/').split('/')[-1]} (metres, Y-up)\no part\n")
    fh.writelines(f"v {x:.5f} {y:.5f} {z:.5f}\n" for x, y, z in verts)
    fh.writelines(f"f {a} {b} {c}\n" for a, b, c in faces)
xs, ys, zs = zip(*verts)
print(f"{out.split('/')[-1]}: {len(verts)} verts, {len(faces)} tris, size {max(xs)-min(xs):.3f} x {max(ys)-min(ys):.3f} x {max(zs)-min(zs):.3f} m")
