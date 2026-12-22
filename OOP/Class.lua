-- Copyright (c) 2021 榆柳松
-- https://github.com/wzhengsen/LuaOOP

-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:

-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.

-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.

local Config = require("OOP.Config");
local i18n = require("OOP.i18n");
if Config.LuaVersion < 5.4 then
    error(i18n "Lua versions that are no longer supported, below lua 5.4 should use the Old_1.1.0+ branch.");
end

local setmetatable = setmetatable;
local getmetatable = getmetatable;
local type = type;
local pcall = pcall;
local error = error;
local next = next;
local select = select;
local d_setmetatable = debug.setmetatable;
local d_getmetatable = debug.getmetatable;
local rawget = rawget;

local Debug = Config.Debug;
local ctor = Config.ctor;
local raw = Config["class.raw"];
local del = Config["class.del"];
local to = Config["class.to"];
local classFuncName = Config["class.class"];
local object = Config["class.object"];

local Internal = require("OOP.Variant.Internal");

local Functions = Debug and require("OOP.Variant.DebugFunctions") or require("OOP.Variant.ReleaseFunctions");
local CreateClassObject = Functions.CreateClassObject;
local class = Functions.class;
local CreateClassTables = Functions.CreateClassTables;
local CheckClass = Functions.CheckClass;
local ResolveBase = Functions.ResolveBase;
local PushBase = Functions.PushBase;
local FinalClasses = Functions.FinalClasses;
local CreateClassIs = Functions.CreateClassIs;
local CreateClassDelete = Functions.CreateClassDelete;
local RetrofitExternalObjectMeta = Functions.RetrofitExternalObjectMeta;
local MakeInternalObjectMeta = Functions.MakeInternalObjectMeta;
local RegisterHandlersAndMembers = Functions.RegisterHandlersAndMembers;
local AttachClassFunctions = Functions.AttachClassFunctions;
local ClassesBanNew = Functions.ClassesBanNew;
local ClassesMetas = Functions.ClassesMetas;
local VirtualClassesMembers = Functions.VirtualClassesMembers;
local ObjectsCls = Internal.ObjectsCls;
local NamedClasses = Internal.NamedClasses;
local AllClasses = Internal.AllClasses;
local ObjectsAll = Internal.ObjectsAll;
local __internal__ = Config.__internal__;


local ClassCreateLayer = 0;
local function ObjectInit(obj,cls,all,singleBase,...)
    -- Only single inheritance supplies an implicit constructor.
    local init = rawget(all,ctor) or (singleBase and cls[ctor]);
    if init then
        -- Avoid recursively polluting the classCreateLayer variable when create a new object in the ctor.
        -- Cache it, after the call, set it to classCreateLayer+tempCreateLayer
        -- The final call ends with the value -1.
        local tempCreateLayer = ClassCreateLayer;
        ClassCreateLayer = 0;
        local ok,msg = pcall(init,obj,...);
        ClassCreateLayer = ClassCreateLayer + tempCreateLayer - 1;
        if not ok then
            error(msg);
        end
    else
        ClassCreateLayer = ClassCreateLayer - 1;
    end
end

local function CreateClassNew(cls,clsAll,handlers,members,singleBase)
    return function(...)
        if Debug then
            if ClassesBanNew[cls] then
                error(i18n "The class/base classes constructor is not accessible.");
            end
            local key = next(VirtualClassesMembers[cls]);
            if nil ~= key then
                error((i18n"Cannot construct class with unoverridden pure virtual functions. - %s"):format(key:sub(2)));
            end
        end
        ClassCreateLayer = ClassCreateLayer + 1;
        local ok,obj,all = pcall(CreateClassObject,cls,...);
        if not ok or nil == obj then
            if obj then
                print(i18n"An error occurred when creating the object -",obj);
            end
            ClassCreateLayer = ClassCreateLayer - 1;
            if not ok then
                error(obj);
            end
            return nil;
        end

        if ClassCreateLayer == 1 then
            RegisterHandlersAndMembers(obj,all,handlers,members);
            local metas = getmetatable(obj);
            if not metas or rawget(metas,__internal__) then
                -- If the object does not have a meta table or if the meta table is internal to LuaOOP,
                -- then it is sufficient to use that meta table directly.
                d_setmetatable(obj,ClassesMetas[cls]);
            else
                -- Otherwise, the meta-table is retrofited.
                ObjectsCls[obj] = cls;
                RetrofitExternalObjectMeta(cls,metas,false);
            end
            ObjectInit(obj,cls,clsAll,singleBase,...);
        else
            ClassCreateLayer = ClassCreateLayer - 1;
        end

        return obj;
    end;
end

---Create a class with an optional name followed by base class tables or names.
---
---@vararg string|table
---@return table @class
function class.new(...)
    local args = {...};
    -- Validate before registering the class name or changing an external metatable.
    local name = type(args[1]) == "string" and args[1] or nil;
    local first = name and 2 or 1;
    local count = select("#", ...);
    local seen = Debug and {};
    for i = first,count do
        local base = args[i];
        if type(base) == "string" then
            base = ResolveBase(base);
            if not base then
                error((i18n "Base class not found. - %s"):format(args[i]));
            end
            args[i] = base;
        end
        if base == nil then
            error(i18n "You cannot inherit a nil value.");
        elseif type(base) ~= "table" then
            error(i18n "Unavailable base class type.");
        elseif Debug then
            if FinalClasses[base] then
                error(i18n "You cannot inherit a final class.");
            elseif seen[base] then
                error(i18n "It is not possible to inherit from the same class repeatedly.");
            end
            seen[base] = true;
        end
    end

    local cls,metas = CheckClass(name);
    if rawget(metas,__internal__) then
        MakeInternalObjectMeta(cls,metas);
    else
        -- The third parameter true indicates that this meta-table was created externally
        -- and that it is forced to transform this meta-table.
        -- That is, the difference between the SOL class and the FILE* class is.
        -- 1. the use of names to force the retrofitting of the SOL class (true).
        -- 2. the use of a table to inherit the FILE* class (false).
        RetrofitExternalObjectMeta(cls,metas,true);
    end

    local all,bases,handlers,members = CreateClassTables(cls);

    local clsMeta = {};
    setmetatable(cls,clsMeta);

    for i = first,count do
        PushBase(cls,bases,args[i],handlers,members,ClassesMetas[cls]);
    end

    AttachClassFunctions(
        cls,
        CreateClassIs(cls),
        CreateClassNew(cls,all,handlers,members,count == first),
        CreateClassDelete(cls)
    );

    clsMeta.__index = Functions.ClassGet;
    clsMeta.__newindex = Functions.ClassSet;
    return cls;
end

if Debug then
    local BreakFunctionWrapper = require("OOP.BaseFunctions").BreakFunctionWrapper;
    class[raw] = function(first, second, third)
        if nil == third then
            if nil == second then
                if "function" ~= type(first) then
                    error((i18n "%s must wrap a function."):format(raw));
                end
                return BreakFunctionWrapper(first);
            else
                return BreakFunctionWrapper(function() return first[second]; end)();
            end
        else
            BreakFunctionWrapper(function() first[second] = third; end)();
        end
    end;
    class[to] = function(obj, cls)
        local t = type(cls);
        if t == "string" then
            cls = NamedClasses[cls];
        elseif t == "table" then
            if not AllClasses[cls] then
                cls = nil;
            end
        end
        if nil == cls then
            error(i18n "A non-existent class is used.");
        end
        local metas = getmetatable(obj);
        if not metas or rawget(metas, __internal__) then
            d_setmetatable(obj, ClassesMetas[cls]);
        else
            RetrofitExternalObjectMeta(cls, metas, false);
            ObjectsCls[obj] = cls;
        end
        if not ObjectsAll[obj] then
            ObjectsAll[obj] = {};
        end
        return obj;
    end;
else
    class[raw] = function(first, second, third)
        if nil == third then
            if nil == second then
                return first;
            else
                return first[second];
            end
        else
            first[second] = third;
        end
    end;
    class[to] = function(obj, cls)
        local t = type(cls);
        if t == "string" then
            cls = NamedClasses[cls];
        elseif t == "table" then
            if not AllClasses[cls] then
                cls = nil;
            end
        end
        if nil == cls then
            return obj;
        end
        local metas = getmetatable(obj);
        if not metas or rawget(metas, __internal__) then
            d_setmetatable(obj, ClassesMetas[cls]);
        else
            RetrofitExternalObjectMeta(cls, metas, false);
            ObjectsCls[obj] = cls;
        end
        if type(obj) == "userdata" and not ObjectsAll[obj] then
            ObjectsAll[obj] = {};
        end
        return obj;
    end;
end

local __internal__ = Config.__internal__;
local __cls__ = Config.__cls__;

class[object] = function(obj)
    local t = type(obj);
    if t == "table" or t == "userdata" then
        local m = d_getmetatable(obj);
        if m and (rawget(m,__internal__) or rawget(m,__cls__)) then
            return true;
        end
    end
    return false;
end;

class[classFuncName] = function(cls)
    return AllClasses[cls] ~= nil;
end;

class[del] = Functions.CallDel;
