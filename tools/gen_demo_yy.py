"""Writes the .yy files of the demo's object, room and scripts, and the resource list of GMHealth.yyp.
Run after adding an event or a script:  python tools/gen_demo_yy.py"""
import os, re, sys
G = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "source", "GMHealth_gml")
EV = {"Create_0": (0, 0), "Step_0": (3, 0), "Draw_64": (8, 64), "Draw_75": (8, 75), "Other_62": (7, 62), "CleanUp_0": (12, 0)}
SCRIPTS = {"GMHealth_API": "GMHealth", "GMHealth_functions": "GMHealth", "GMHealth_pretend": "GMHealth", "scr_gh_demo": "Demo/Scripts", "scr_gh_tests": "Demo/Scripts"}
o = "obj_gh_demo"
d = os.path.join(G, "objects", o)
evs = []
for f in sorted(os.listdir(d)):
    if not f.endswith(".gml"): continue
    t, n = EV[f[:-4]]
    evs.append('    {"$GMEvent":"v1","%%Name":"","collisionObjectId":null,"eventNum":%d,"eventType":%d,"isDnD":false,"name":"","resourceType":"GMEvent","resourceVersion":"2.0",},' % (n, t))
open(os.path.join(d, o + ".yy"), "w", newline="\n").write('''{
  "$GMObject":"",
  "%%Name":"%s",
  "eventList":[
%s
  ],
  "managed":true,
  "name":"%s",
  "overriddenProperties":[],
  "parent":{"name":"Objects","path":"folders/Demo/Objects.yy",},
  "parentObjectId":null,
  "persistent":false,
  "physicsAngularDamping":0.1,
  "physicsDensity":0.5,
  "physicsFriction":0.2,
  "physicsGroup":1,
  "physicsKinematic":false,
  "physicsLinearDamping":0.1,
  "physicsObject":false,
  "physicsRestitution":0.1,
  "physicsSensor":false,
  "physicsShape":1,
  "physicsShapePoints":[],
  "physicsStartAwake":true,
  "properties":[],
  "resourceType":"GMObject",
  "resourceVersion":"2.0",
  "solid":false,
  "spriteId":null,
  "spriteMaskId":null,
  "visible":true,
}''' % (o, "\n".join(evs), o))
for s, folder in SCRIPTS.items():
    os.makedirs(os.path.join(G, "scripts", s), exist_ok=True)
    open(os.path.join(G, "scripts", s, s + ".yy"), "w", newline="\n").write('''{
  "$GMScript":"v1",
  "%%Name":"%s",
  "isCompatibility":false,
  "isDnD":false,
  "name":"%s",
  "parent":{"name":"%s","path":"folders/%s.yy",},
  "resourceType":"GMScript",
  "resourceVersion":"2.0",
}''' % (s, s, folder.split("/")[-1], folder))
room = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "room_template.yy")).read()
os.makedirs(os.path.join(G, "rooms", "rm_gh_demo"), exist_ok=True)
open(os.path.join(G, "rooms", "rm_gh_demo", "rm_gh_demo.yy"), "w", newline="\n").write(room)
p = os.path.join(G, "GMHealth.yyp")
y = open(p, encoding="utf-8").read()
res = ['    {"id":{"name":"ExtensionCore","path":"extensions/ExtensionCore/ExtensionCore.yy",},},',
       '    {"id":{"name":"GMHealth","path":"extensions/GMHealth/GMHealth.yy",},},',
       '    {"id":{"name":"ExtensionCore_api","path":"scripts/ExtensionCore_api/ExtensionCore_api.yy",},},',
       '    {"id":{"name":"ExtensionCore_exports","path":"scripts/ExtensionCore_exports/ExtensionCore_exports.yy",},},']
res += ['    {"id":{"name":"%s","path":"scripts/%s/%s.yy",},},' % (s, s, s) for s in SCRIPTS]
res += ['    {"id":{"name":"obj_gh_demo","path":"objects/obj_gh_demo/obj_gh_demo.yy",},},',
        '    {"id":{"name":"rm_gh_demo","path":"rooms/rm_gh_demo/rm_gh_demo.yy",},},']
y = re.sub(r'"resources":\[.*?\n  \],', '"resources":[\n' + "\n".join(res) + '\n  ],', y, flags=re.S)
y = re.sub(r'"RoomOrderNodes":\[.*?\n  \],', '"RoomOrderNodes":[\n    {"roomId":{"name":"rm_gh_demo","path":"rooms/rm_gh_demo/rm_gh_demo.yy",},},\n  ],', y, flags=re.S)
open(p, "w", encoding="utf-8", newline="\n").write(y)
print("ok")
