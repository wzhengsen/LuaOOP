local Debug = require("OOP.Config").Debug;

-- Multiple Inheritance.
local Point = require("Test.TestSingleClass").Point;
local Point3D = class(Point);

Point3D.z = 0;

function Point3D:ctor(x,y,z)
    Point.ctor(self,x,y);
    if z then
        self.z = z;
    end
end

function Point3D:dtor()
    print(self,"The Point3D has been destructed here.")
end

function Point3D:GetXYZ()
    local x,y = self:GetXY();
    return x,y,self.z;
end

function Point3D:GetTableXYZ()
    local x,y = self:GetXY();
    local z = self.z;
    return {
        x = x,
        y = y,
        z = z
    };
end

local Color = class("Color");
Color.r = 0;
Color.g = 0;
Color.b = 0;
function Color:ctor(r,g,b)
    if r and g and b then
        self.r = r;
        self.g = g;
        self.b = b;
    end
end

function Color:dtor()
    print(self,"The Color has been destructed here.")
end

function Color:GetRGB()
    return self.r,self.g,self.b;
end

function Color:GetTableRGB()
    return {
        r = self.r,
        g = self.g,
        b = self.b
    };
end

local Vertex = class(Point3D,Color);
function Vertex:ctor(p,c)
    if p then
        Point3D.ctor(self,p.x,p.y,p.z);
    end
    if c then
        Color.ctor(self,c.r,c.g,c.b);
    end
end

function Vertex:dtor()
    print(self,"The Vertex has been destructed here.")
end

local vertex = Vertex.new({x = 0,y = 1,z = 2},{r = 99,g = 88, b = 77});

local _x,_y = vertex:GetXY();
local x,y,z = vertex:GetXYZ();
local r,g,b = vertex:GetRGB();
assert(_x == x and _y == y);
assert(x == 0 and y == 1 and z == 2);
assert(r == 99 and g == 88 and b == 77);

local xyzT = vertex:GetTableXYZ();
local rgbT = vertex:GetTableRGB();
assert(x == xyzT.x and y == xyzT.y and z == xyzT.z);
assert(r == rgbT.r and g == rgbT.g and b == rgbT.b);

vertex:delete();


-- Resolution is immediate. A failed lookup must not reserve the new name.
assert(not pcall(class,"Color4","UnknownBase"));
local Color4 = class("Color4","Color");
assert(Color4.is(Color));
local Mixed = class(Point,"Color");
assert(Mixed.is(Point) and Mixed.is(Color));
if Debug then
    assert(not pcall(class,Color,"Color"));
    class.final("FinalBase");
    assert(not pcall(class,"FromFinal","FinalBase"));
end

Color4.a = 0;

function Color4:ctor(r,g,b,a)
    Color.ctor(self,r,g,b);
    if a then
        self.a = a;
    end
end

local c4 = Color4.new();
assert(0 == c4.a);
assert(0 == c4.r);
assert(0 == c4.g);
assert(0 == c4.b);
c4 = Color4.new(255,0,127,1);
assert(1 == c4.a);
assert(255 == c4.r);
assert(0 == c4.g);
assert(127 == c4.b);

-- Registry metatables take precedence over the LuaOOP name mapping.
local registry = debug.getregistry();
local saved = registry.Color;
local external = {r = false, __index = {GetRGB = function() return "external"; end}};
registry.Color = external;
local FromRegistry = class("FromRegistry","Color");
registry.Color = nil;
local FromMapping = class("FromMapping","Color");
registry.Color = saved;
assert(FromRegistry.is(external) and not FromRegistry.is(Color));
assert(FromRegistry.new().r == false);
external.__index.GetRGB = nil;
assert(FromRegistry.new():GetRGB() == "external");
assert(FromMapping.is(Color) and FromMapping.new(42,1,2):GetRGB() == 42);

-- In a diamond, methods and properties inherited by the first base
-- take precedence over overrides in the second base.
local Root = class();
Root.private.flag = false;
Root.static.enabled = false;
function Root:GetFlag()
    return self.flag;
end

function Root.get:Flag()
    return self.flag;
end
function Root.set:Flag(value)
    self.flag = value;
end

function Root.static.get:Enabled()
    return self.enabled;
end
function Root.static.set:Enabled(value)
    self.enabled = value;
end

local constructed,destructed = 0,0;
function Root:ctor()
    constructed = constructed + 1;
end
function Root:dtor()
    destructed = destructed + 1;
end

local Left = class(Root);
function Left:ReadPrivate()
    return self.flag;
end
local Right = class(Root);
function Right:GetFlag()
    return "right";
end
function Right.get:Flag()
    return "right";
end
function Right.set:Flag(value)
    self.right = value;
end

local Diamond = class(Left,Right);
local obj = Diamond.new();
-- Multiple inheritance requires explicit constructor calls.
assert(constructed == 0);
assert(obj:GetFlag() == false and obj.Flag == false);
obj.Flag = true;
assert(Diamond.GetFlag(obj) == true and obj.Flag == true and obj.right == nil);
assert(Diamond.get.Flag(obj) == true);
Diamond.set.Flag(obj,false);
assert(obj.Flag == false);
local canRead = pcall(obj.ReadPrivate,obj);
assert(canRead == not Debug);

assert(Diamond.enabled == false and Diamond.Enabled == false);
assert(obj.enabled == nil and obj.Enabled == nil);
Diamond.Enabled = true;
assert(Diamond.enabled == true and Diamond.Enabled == true);
obj:delete();
-- The common base is destructed once.
assert(destructed == 1);

local right = Right.new();
assert(constructed == 1);
right.Flag = 42;
assert(right:GetFlag() == "right" and right.Flag == "right" and right.right == 42);

-- Existing subclasses keep their definitions even when inherited again.
local Original = class();
Original.value = 1;
function Original:Read()
    return self.value;
end
function Original.get:Value()
    return self:Read();
end
function Original.set:Value(value)
    self.value = value;
end
local Snapshot = class(Original);
Original.value = 2;
Original.extra = true;
function Original:Read()
    return -1;
end
function Original.get:Value()
    return -2;
end
function Original.set:Value(value)
    self.value = -3;
end
function Original:LateMethod()
end
function Original.get:LateProperty()
    return true;
end

local Grandchild = class(Snapshot);
local old = Grandchild.new();
assert(Grandchild.value == 1 and old:Read() == 1 and old.Value == 1);
old.Value = 42;
assert(old.value == 42 and Grandchild.Read(old) == 42);
assert(old.extra == nil and old.LateMethod == nil and old.LateProperty == nil);
assert(Grandchild.LateMethod == nil and Grandchild.extra == nil);
local current = class(Original).new();
assert(current.value == 2 and current:Read() == -1 and current.Value == -2);
current.Value = 42;
assert(current.value == -3 and current.extra and current.LateProperty);

-- The winning definition and its access permissions must come from the same base.
local Other = class();
Other.private.static.Read = 17;
Other.value = 100;
local Combined = class(Snapshot,Other);
assert(Combined.value == 1 and Combined.new():Read() == 1);
assert(Combined.Read == Snapshot.Read);

local Empty = class();
Empty.hidden = nil;
local Secret = class();
Secret.private.hidden = 19;
local Public = class();
function Public.get:hidden()
    return 2;
end
local MixedAccess = class(Empty,Secret,Public);
local ok,value = pcall(function()
    return MixedAccess.new().hidden;
end);
assert(ok == not Debug);
if ok then
    assert(value == 19);
end

local Shared = class();
Shared.static.Count = 4;
function Shared.get:Count()
    return Shared.Count + 1;
end
local Derived = class(Shared);
assert(Derived.Count == 4 and Derived.new().Count == 5);
