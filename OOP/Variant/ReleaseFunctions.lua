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

local getmetatable = getmetatable;
local setmetatable = setmetatable;
local rawset = rawset;
local rawget = rawget;
local rawequal = rawequal;
local pairs = pairs;
local ipairs = ipairs;
local type = type;
local select = select;
local d_setmetatable = debug.setmetatable;
local next = next;

local Config = require("OOP.Config");
local i18n = require("OOP.i18n");
local Internal = require("OOP.Variant.Internal");
local class = require("OOP.BaseClass");
local BaseFunctions = require("OOP.BaseFunctions");

local Copy = BaseFunctions.Copy;
local IsBase = BaseFunctions.IsBase;

local E_Handlers = require("OOP.Event").handlers;
local R = require("OOP.Router");
local Router = R.Router;
local BitsMap = R.BitsMap;
local Begin = R.Begin;
local DefineMember = R.DefineMember;

local delete = Config.delete;
local dtor = Config.dtor;

local new = Config.new;
local is = Config.is;

local __internal__ = Config.__internal__;
local __singleton = Config.__singleton;
local Instance = Config.Instance;
local handlers = Config.handlers;
local friends = Config.friends;
local __new = Config.__new;
local __delete = Config.__delete;
local Meta = Config.Meta;
local static = Config.Qualifiers.static;
local get = Config.get;
local set = Config.set;
local __cls__ = Config.__cls__;

local MetaMapName = Config.MetaMapName;

local null = class.null;

local Functions = Internal;
local NamedClasses = Functions.NamedClasses;
local AllClasses = Functions.AllClasses;
local ClassesReadable = Functions.ClassesReadable;
local ClassesWritable = Functions.ClassesWritable;
local ClassesHandlers = Functions.ClassesHandlers;
local ClassesBases = Functions.ClassesBases;
local ClassesAll = Functions.ClassesAll;
local ClassesPermissions = Functions.ClassesPermissions;
local ClassesInherited = Functions.ClassesInherited;
local ClassesDestructors = Functions.ClassesDestructors;
local ClassesMembers = Functions.ClassesMembers;
local ClassesMetas = Functions.ClassesMetas;
local ClassesNew = Functions.ClassesNew;
local ClassesDelete = Functions.ClassesDelete;
local ClassesSingleton = Functions.ClassesSingleton;
local ClassesStatic = Functions.ClassesStatic;
local ObjectsAll = Functions.ObjectsAll;
local ObjectsCls = Functions.ObjectsCls;
local DeathMark = Functions.DeathMark;

local ClearMembersInRelease = Config.ClearMembersInRelease;

---Get the single instance, where it is automatically judged empty
---and does not require the user to care.
---
---@param self any
---@param call function
---
local function GetSingleton(self,call)
    local s = ClassesSingleton[self];
    if null(s) then
        s = call(self);
        ClassesSingleton[self] = s;
    end
    return s;
end

---Destroy the single instance.
---It is mapped to Instance property.
---
---@param self table
---@param val nil   This parameter must be a nil value.
---
local function DestroySingleton(self,val)
    if nil == val then
        local s = ClassesSingleton[self];
        if not null(s) then
            s:delete();
            ClassesSingleton[self] = nil;
        end
    end
end

local registry = debug.getregistry();

local function ResolveBase(name)
    local mt = rawget(registry,name);
    if type(mt) == "table" then
        if not rawget(mt,__internal__) then
            return mt;
        end
        -- An internal instance metatable represents its owning class. The
        -- methods and permissions live on the class, not on the metatable.
        local owner = rawget(mt,__cls__);
        if AllClasses[owner] then
            return owner;
        end
    end
    return NamedClasses[name];
end

---Create the class and return the instance metatable to initialize or adapt.
---@param name? string
---@return table @cls
---@return table @metas
local function CheckClass(name)
    if name and NamedClasses[name] then
        error((i18n'You cannot use this name "%s", which is already used by other class.'):format(name));
    end

    local cls = {};
    local metas = {[__internal__] = true,[__cls__] = cls};
    ClassesMetas[cls] = metas;
    if name then
        NamedClasses[name] = cls;
        NamedClasses[cls] = name;
        local registered = rawget(registry,name);
        if type(registered) == "table" and not rawget(registered,__internal__) then
            return cls,registered;
        end
        -- Preserve unrelated non-table registry entries.
        if registered == nil or type(registered) == "table" then
            rawset(registry,name,metas);
        end
    end
    return cls,metas;
end

-- Retrofitting a userdata replaces its __index with a function. Keep the
-- original method table available to classes inheriting the metatable later.
local ExternalIndexes = setmetatable({},Internal.WeakTable);
local function SaveExternalIndex(metas)
    local index = rawget(metas,"__index");
    if type(index) == "table" then
        ExternalIndexes[metas] = index;
    end
    return index;
end

-- The first base providing a key wins, including when the value is false.
local function Inherit(dest,source)
    if source then
        for key,value in pairs(source) do
            if dest[key] == nil then
                dest[key] = value;
            end
        end
    end
end

-- Resolve a name as a single member or as a pair of independent accessors.
-- A later base may supply the missing half of a property.
local function InheritMembers(cls,base,members)
    local methods = ClassesInherited[cls];
    local static = ClassesStatic[cls];
    local readable = ClassesReadable[cls];
    local writable = ClassesWritable[cls];
    local permissions = ClassesPermissions and ClassesPermissions[cls];
    local basePermissions = ClassesPermissions and ClassesPermissions[base];

    local function Available(dest,key,value)
        if methods[key] ~= nil or members[key] ~= nil or dest[key] ~= nil then
            return false;
        end
        if dest == readable or dest == writable then
            return static[key] == nil or not value[2];
        end
        local getter,setter = readable[key],writable[key];
        if dest == static then
            return not ((getter and getter[2]) or (setter and setter[2]));
        end
        return static[key] == nil and getter == nil and setter == nil;
    end

    local function Merge(dest,source)
        local accessor = dest == readable or dest == writable;
        -- External tables may define __pairs. Only inherit their raw keys.
        for key,value in next,source do
            if Available(dest,key,value) then
                dest[key] = value;
                if permissions and not accessor and (type(key) == "string" or type(key) == "number") then
                    -- A previous base may have declared a nil field. Use the
                    -- permission of the base that actually supplied the value.
                    local k = "n" .. key;
                    permissions[k] = basePermissions and basePermissions[k] or {cls,Functions.Permission.public};
                end
            end
        end
    end

    Merge(methods,base);
    if AllClasses[base] then
        if ClassesAll then
            Merge(methods,ClassesAll[base]);
        end
        Merge(methods,ClassesInherited[base]);
        Merge(members,ClassesMembers[base]);
        -- Static values share their storage until a subclass redeclares the key.
        Merge(static,ClassesStatic[base]);
        Merge(readable,ClassesReadable[base]);
        Merge(writable,ClassesWritable[base]);
        return rawget(ClassesAll and ClassesAll[base] or base,dtor);
    end

    local index = rawget(base,"__index");
    if type(index) ~= "table" then
        index = ExternalIndexes[base];
    end
    local del = rawget(base,dtor);
    if index and not rawequal(index,base) then
        Merge(methods,index);
        del = del or rawget(index,dtor);
    end
    return del;
end

local function PushBase(cls,bases,base,handlers,members,metas)
    local del = InheritMembers(cls,base,members);

    -- Snapshot the destructor order and deduplicate common ancestors in diamonds.
    local destructors = ClassesDestructors[cls];
    if del and not bases[base] then
        local pms = ClassesPermissions and ClassesPermissions[base];
        destructors[#destructors + 1] = {base,del,pms and pms["n" .. dtor]};
    end
    bases[base] = true;
    if AllClasses[base] then
        for _,entry in ipairs(ClassesDestructors[base]) do
            if not bases[entry[1]] then
                destructors[#destructors + 1] = entry;
            end
        end
        Inherit(bases,ClassesBases[base]);
        Inherit(handlers,ClassesHandlers[base]);
    end
    local found = ClassesMetas[base];
    if found then
        for key,_ in pairs(Meta) do
            local meta = found[key];
            if nil ~= meta and nil == metas[key] then
                metas[key] = meta;
            end
        end
    end

    local bmt = getmetatable(base);
    if bmt then
        local mt = getmetatable(cls);
        for key,_ in pairs(Meta) do
            local meta = bmt[key];
            if nil == mt[key] and nil ~= meta then
                mt[key] = meta;
            end
        end
    end

    ClassesNew[cls] = ClassesNew[cls] or ClassesNew[base];
    ClassesDelete[cls] = ClassesDelete[cls] or ClassesDelete[base];
end

---If there is no parameter,it means the return value is the current type.
---@return table
local function ClassIs(cls,...)
    local len = select("#",...);
    if 0 == len then
        return cls;
    end
    local baseCls = (...);
    if baseCls == nil then
        return false;
    elseif rawequal(baseCls,cls) then
        return true;
    end
    return IsBase(cls,baseCls);
end

local function CreateClassIs(cls)
    return function (...)
        return ClassIs(cls,...);
    end;
end

---Creates an object of a class that will be created using the create function if it exists,
---otherwise a table is created.
---Returns the object created and the table holding the members of that object.
---
---@param cls table
---@return "table?|userdata?"
---@return "table?"
local function CreateClassObject(cls,...)
    local _new = ClassesNew[cls];
    local obj = _new and _new(...) or {};
    local all = nil;
    local t = type(obj);
    if "table" == t then
        all = obj;
    elseif nil ~= obj then
        -- Try to get a pre-existing 'all' table (nested constructs may exist).
        all = ObjectsAll[obj];
        if nil == all then
            all = {};
            ObjectsAll[obj] = all;
        end
    end
    return obj,all;
end

local function RegisterHandlersAndMembers(obj,all,handlers,members)
    for key,func in pairs(handlers) do
        -- Automatically listens to events.
        E_Handlers.On(key,obj,func);
    end
    for key,value in pairs(members) do
        -- Automatically set member of object.
        -- Before the instance can change the meta-table, its members must be set.
        rawset(all,key,Copy(value));
    end
end

local HandlersControlObj = nil;
local HandlersControl = setmetatable({},{
    __newindex = function (_,key,value)
        if nil == value then
            -- If value is nil,we remove the response of this event name.
            E_Handlers.Remove(key,HandlersControlObj);
        elseif value == false or value == true then
            -- If value is a boolean,we enable/disable it.
            E_Handlers.Enabled(key,HandlersControlObj,value);
        elseif type(value) == "function" then
            -- If value is a function,we reset the response of this event name.
            E_Handlers.Remove(key,HandlersControlObj);
            E_Handlers.On(key,HandlersControlObj,value);
        else
            -- If value is a number,we sort it.
            E_Handlers.Order(key,HandlersControlObj,math.floor(value));
        end
    end
});

---Generate a meta-table for an internal object.
---
---@param cls table
---@return table
---
local function MakeInternalObjectMeta(cls,metas)
    metas.__index = function (sender,key)
        if key == handlers then
            HandlersControlObj = sender;
            return HandlersControl;
        end
        local ret = nil;
        local all = ObjectsAll[sender];
        if all then
            ret = all[key];
            if nil ~= ret then
                return ret;
            end
        end

        -- Check the properties of current class.
        local property = ClassesReadable[cls][key];
        if property and not property[2] then
            return property[1](sender);
        end

        -- Check the key of current class.
        ret = rawget(cls,key);
        if nil ~= ret then
            return ret;
        end

        return ClassesInherited[cls][key];
    end;
    metas.__newindex = function (sender,key,value)
        local property = ClassesWritable[cls][key];
        if property and not property[2] then
            property[1](sender,value);
            return;
        end
        local all = ObjectsAll[sender];
        if all then
            all[key] = value;
            return;
        end
        rawset(sender,key,value);
    end;
    return metas;
end

local function RetrofiteMetaMethod(_cls, metas, name, forceRetrofit)
    --- Since the meta table may still be used for external classes or other classes after being retrofitted,
    --- the custom meta method goes through the sender to find it.
    local oldMeta = rawget(metas, name);
    if name == "__gc" or name == "__close" then
        rawset(metas,name,function (sender)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender);
            end
        end);
    elseif name == "__eq" then
        rawset(metas,name,function (sender,other)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender,other);
            end
            return rawequal(sender,other);
        end);
    elseif name == "__tostring" then
        rawset(metas,name,function (sender)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender);
            end
            return (rawget(metas,"__name") or type(sender)) .. " - LuaOOP Object.";
        end);
    elseif name == "__len" then
        rawset(metas,name,function (sender)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender);
            end
            return rawlen(sender);
        end);
    elseif name == "__pairs" then
        rawset(metas,name,function (sender)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender);
            end
            return next,sender,nil;
        end);
    else
        rawset(metas,name,function (sender,...)
            local cls = ObjectsCls[sender];
            if nil == cls and forceRetrofit then
                ObjectsCls[sender] = _cls;
                cls = _cls;
            end
            local meta = cls and ClassesMetas[cls][name] or oldMeta;
            if meta then
                return meta(sender,...);
            end
            error((i18n"This meta method is not implemented. - %s"):format(name));
        end);
    end
end

local function RetrofitExternalObjectMeta(cls,metas,forceRetrofit)
    if rawget(metas,__cls__) then
        return;
    end
    rawset(metas,__cls__,cls);
    -- Attempt to retrofit the meta-table.
    -- Only __index and __newindex will integrate the logic,
    -- the logic of other meta methods will be overwritten.
    for name,_ in pairs(Meta) do
        RetrofiteMetaMethod(cls,metas,name,forceRetrofit);
    end

    local index = SaveExternalIndex(metas);
    local indexFunc = "function" == type(index);
    local newIndex = rawget(metas,"__newindex");
    local newIndexFunc =  "function" == type(newIndex);
    rawset(metas,"__index",function (sender,key)
        local oCls = ObjectsCls[sender];
        if nil == oCls and forceRetrofit then
            ObjectsCls[sender] = cls;
            oCls = cls;
        end
        if oCls then
            if key == handlers then
                HandlersControlObj = sender;
                return HandlersControl;
            end

            -- Check self all.
            local all = ObjectsAll[sender];
            local ret = nil;
            if all then
                ret = all[key];
                if nil ~= ret then
                    return ret;
                end
            end

            -- Check cls methods and members.
            ret = rawget(oCls,key);
            if nil ~= ret then
                return ret;
            end

            -- Check cls properties.
            local property = ClassesReadable[oCls][key];
            if property and not property[2] then
                return property[1](sender);
            end
            ret = ClassesInherited[oCls][key];
            if nil ~= ret then
                return ret;
            end
        end
        -- Finally, check the original method or table.
        if index then
            if indexFunc then
                return index(sender,key);
            end
            return index[key];
        end
    end);
    rawset(metas,"__newindex",function (sender,key,value)
        local oCls = ObjectsCls[sender];
        if nil == oCls and forceRetrofit then
            ObjectsCls[sender] = cls;
            oCls = cls;
        end
        if oCls then
            local property = ClassesWritable[oCls][key];
            if property and not property[2] then
                property[1](sender,value);
                return;
            end
            local all = ObjectsAll[sender];
            if all == nil and forceRetrofit then
                all = {};
                ObjectsAll[sender] = all;
            end
            all[key] = value;
        else
             -- Finally, write by the original method.
            if newIndex then
                if newIndexFunc then
                    newIndex(sender,key,value);
                elseif newIndex then
                    newIndex[key] = value;
                end
            else
                local t = type(sender);
                if "table" == t then
                    rawset(sender,key,value);
                else
                    error((i18n"attempt to index a %s value."):format(t));
                end
            end
        end
    end);
end

local function CascadeDelete(self,cls)
    local del = rawget(cls,dtor);
    if del then
        del(self);
    end
    for _,entry in ipairs(ClassesDestructors[cls]) do
        entry[2](self);
    end
end

local function CallDel(self)
    CascadeDelete(self,self[is]());
    DeathMark[self] = true;
    ObjectsAll[self] = nil;
end

local CreateClassDelete = ClearMembersInRelease and function(cls)
    return function (self)
        CascadeDelete(self,cls);
        local d = ClassesDelete[cls];
        if d then
            d(self);
        else
            local ut = "userdata" == type(self);
            if ut then
                d_setmetatable(self,nil);
            else
                setmetatable(self,nil);
                for k,_ in pairs(self) do
                    self[k] = nil;
                end
            end
        end
        DeathMark[self] = true;
        ObjectsAll[self] = nil;
    end
end or
function (cls)
    return function (self)
        CascadeDelete(self,cls);
        local d = ClassesDelete[cls];
        if d then
            d(self);
        else
            ("userdata" == type(self) and d_setmetatable or setmetatable)(self,nil);
        end
        DeathMark[self] = true;
        ObjectsAll[self] = nil;
    end
end

---Create a class table with base info.
---
---@param cls table
---@return table @all
---@return table @bases
---@return table @handlers
---@return table @members
local function CreateClassTables(cls)
    local bases = {};
    local handlers = {};
    local members = {};

    AllClasses[cls] = true;
    ClassesBases[cls] = bases;
    ClassesInherited[cls] = {};
    ClassesDestructors[cls] = {};
    ClassesHandlers[cls] = handlers;
    ClassesStatic[cls] = {};

    ClassesReadable[cls] = {};
    ClassesWritable[cls] = {};
    ClassesMembers[cls] = members;

    return cls,bases,handlers,members;
end

local function AttachClassFunctions(cls,_is,_new,_delete)
    local static = ClassesStatic[cls];
    cls[is] = _is;
    static[new] = {_new};
    cls[delete] = _delete;
end

---In non-debug mode, no access qualifiers are considered.
---
---@param cls table
---@param key any
---@return any
---
local function ClassGet(cls,key)
    if BitsMap[key] then
        return Begin(Router,cls,key);
    end
    if key == handlers then
        return ClassesHandlers[cls];
    end
    -- Check the properties first.
    local property = ClassesReadable[cls][key];
    if property and property[2] then
        -- Is static property?
        -- Class can't access object's property directly.
        return property[1](cls);
    end
    local ret = ClassesStatic[cls][key];
    if nil ~= ret then
        return ret[1];
    end
    ret = ClassesMembers[cls][key];
    if nil ~= ret then
        return ret;
    end
    return ClassesInherited[cls][key];
end

local function ClassSet(cls,key,value)
    if key == __singleton then
        -- Register "Instance" automatically.
        cls[static][get][Instance] = function ()
            return GetSingleton(cls,value);
        end;
        cls[static][set][Instance] = function (_,val)
            DestroySingleton(cls,val);
        end;
        return;
    elseif key == __new then
        ClassesNew[cls] = value;
        return;
    elseif key == __delete then
        ClassesDelete[cls] = value;
        return;
    elseif key == friends or nil == key then
        return;
    else
        local property = ClassesWritable[cls][key];
        if property and property[2] then
            -- Is static property?
            -- Class can't access object's property directly.
            property[1](cls,value);
            return;
        end
        local meta = MetaMapName[key];
        if meta then
            ClassesMetas[cls][meta] = value;
            return;
        end
        local slot = ClassesStatic[cls][key];
        if slot and type(value) ~= "function" then
            slot[1] = value;
        else
            DefineMember(cls,key,value,0,slot ~= nil);
        end
    end
end

Functions.class = class;
Functions.GetSingleton = GetSingleton;
Functions.DestroySingleton = DestroySingleton;
Functions.CheckClass = CheckClass;
Functions.ResolveBase = ResolveBase;
Functions.SaveExternalIndex = SaveExternalIndex;
Functions.PushBase = PushBase;
Functions.CreateClassIs = CreateClassIs;
Functions.CreateClassDelete = CreateClassDelete;
Functions.CreateClassObject = CreateClassObject;
Functions.CallDel = CallDel;
Functions.MakeInternalObjectMeta = MakeInternalObjectMeta;
Functions.RegisterHandlersAndMembers = RegisterHandlersAndMembers;
Functions.RetrofitExternalObjectMeta = RetrofitExternalObjectMeta;
Functions.RetrofiteMetaMethod = RetrofiteMetaMethod;
Functions.CreateClassTables = CreateClassTables;
Functions.AttachClassFunctions = AttachClassFunctions;
Functions.Inherit = Inherit;
Functions.ClassGet = ClassGet;
Functions.ClassSet = ClassSet;
Functions.CascadeDelete = CascadeDelete;

return Functions;
