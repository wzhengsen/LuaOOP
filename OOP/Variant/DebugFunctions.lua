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

local setmetatable = setmetatable;
local d_setmetatable = debug.setmetatable;
local rawset = rawset;
local rawget = rawget;
local rawequal = rawequal;
local type = type;
local pairs = pairs;
local ipairs = ipairs;
local warn = warn;

local Config = require("OOP.Config");
local i18n = require("OOP.i18n");

local BaseFunctions = require("OOP.BaseFunctions");
local FunctionWrapper = BaseFunctions.FunctionWrapper;
local CheckPermission = BaseFunctions.CheckPermission;

local E_Handlers = require("OOP.Event").handlers;

local R = require("OOP.Router");
local Router = R.Router;
local BitsMap = R.BitsMap;
local Permission = R.Permission;
local Begin = R.Begin;
local DefineMember = R.DefineMember;

local new = Config.new;
local delete = Config.delete;
local nNew = "n" .. new;
local nDelete = "n" .. delete;
local is = Config.is;
local ctor = Config.ctor;
local dtor = Config.dtor;
local nCtor = "n" .. ctor;
local nDtor = "n" .. dtor;
local __new = Config.__new;
local __delete = Config.__delete;
local __cls__ = Config.__cls__;

local static = Config.Qualifiers.static;
local get = Config.get;
local set = Config.set;

local friends = Config.friends;
local __singleton = Config.__singleton;
local Instance = Config.Instance;
local handlers = Config.handlers;
local Meta = Config.Meta;

local MetaMapName = Config.MetaMapName;

local PropertyBehavior = Config.PropertyBehavior;

local Functions = require("OOP.Variant.ReleaseFunctions");
local R_GetSingleton = Functions.GetSingleton;
local R_DestroySingleton = Functions.DestroySingleton;
local R_RetrofiteMetaMethod = Functions.RetrofiteMetaMethod;
local Inherit = Functions.Inherit;
local R_PushBase = Functions.PushBase;
local R_CreateClassObject = Functions.CreateClassObject;
local R_CreateClassTables = Functions.CreateClassTables;
local FinalClassesMembers = Functions.FinalClassesMembers;
local VirtualClassesMembers = Functions.VirtualClassesMembers;
local VirtualClassesPermissons = Functions.VirtualClassesPermissons;
local NamedClasses = Functions.NamedClasses;
local ClassesReadable = Functions.ClassesReadable;
local ClassesWritable = Functions.ClassesWritable;
local ClassesHandlers = Functions.ClassesHandlers;
local ClassesChildren = Functions.ClassesChildren;
local ClassesInherited = Functions.ClassesInherited;
local ClassesDestructors = Functions.ClassesDestructors;
local ClassesMembers = Functions.ClassesMembers;
local ClassesMetas = Functions.ClassesMetas;
local ClassesBanNew = Functions.ClassesBanNew;
local ClassesBanDelete = Functions.ClassesBanDelete;
local ClassesNew = Functions.ClassesNew;
local ClassesDelete = Functions.ClassesDelete;
local ObjectsAll = Functions.ObjectsAll;
local ObjectsCls = Functions.ObjectsCls;
local ClassesStatic = Functions.ClassesStatic;

local ClassesAll = Functions.ClassesAll;
local ClassesPermissions = Functions.ClassesPermissions;
local ClassesFriends = Functions.ClassesFriends;
local ClassesAllFunctions = Functions.ClassesAllFunctions;
local WeakTable = Functions.WeakTable;
local AccessStack = Functions.AccessStack;
local DeathMark = Functions.DeathMark;

local ReservedWord = Functions.ReservedWord;

local p_public = Permission.public;
local p_protected = Permission.protected;
local p_private = Permission.private;
local p_static = Permission.static;

local class = require("OOP.BaseClass");
local c_delete = class.delete;

local HandlersControlObj = nil;
local HandlersControl = setmetatable({},{
    __newindex = function (_,key,value)
        if nil == HandlersControlObj then
            return;
        end
        if "string" ~= type(key) then
            error((i18n"The key of the object's %s must be a string"):format(handlers));
        end
        local vt = type(value);
        if nil == value then
            -- If value is nil,we remove the response of this event name.
            E_Handlers.Remove(key,HandlersControlObj);
        elseif value == false or value == true then
            -- If value is a boolean,we enable/disable it.
            E_Handlers.Enabled(key,HandlersControlObj,value);
        elseif vt == "function" then
            -- If value is a function,we reset the response of this event name.
            E_Handlers.Remove(key,HandlersControlObj);
            E_Handlers.On(key,HandlersControlObj,FunctionWrapper(HandlersControlObj[is](),value));
        elseif vt == "number" then
            -- If value is a number,we sort it.
            E_Handlers.Order(key,HandlersControlObj,math.floor(value));
        else
            error((i18n"The object's %s can only accpet number/function/boolean/nil."):format(handlers));
        end
    end
});

local function GetAndCheck(cls,sender,key)
    if key == nil then return nil; end
    if key == handlers then
        HandlersControlObj = sender;
        return HandlersControl;
    end
    -- Check the properties of current class.
    local pre = "n";
    local property = ClassesReadable[cls][key];
    if property and not property[2] then
        pre = "g";
    end

    if not CheckPermission(cls, pre .. key, 4, false, true) then
        return nil;
    end

    -- Check self __all__ first.
    -- Some objects may be created externally and have no 'all' table,
    -- so create one manually at this point.
    local all = ObjectsAll[sender];
    if nil == all then
        all = {};
        ObjectsAll[sender] = all;
    end
    local ret = all[key];
    if nil ~= ret then
        return ret;
    end
    -- Check the key of current class.
    ret = rawget(cls,key);
    if nil ~= ret then
        return ret;
    end

    if pre == "g" then
        return property[1](sender);
    else
        property = ClassesWritable[cls][key];
        if property and not property[2] then
            if PropertyBehavior ~= 2 then
                if PropertyBehavior == 0 then
                    warn(("You can't read a write-only property. - %s"):format(key));
                elseif PropertyBehavior == 1 then
                    error((i18n"You can't read a write-only property. - %s"):format(key));
                end
                return nil;
            end
        end
    end
    -- Check current class.
    ret = ClassesAll[cls][key];
    if nil ~= ret then
        return ret;
    end
    return ClassesInherited[cls][key];
end

local function SetAndCheck(cls,sender,key,value)
    if key == nil then return; end
    -- The reserved words cannot be used.
    if ReservedWord[key] then
        error((i18n"%s is a reserved word and you can't set it."):format(key));
    end
    local pre = "n";
    local property = ClassesWritable[cls][key];
    if property and not property[2] then
        pre = "s";
    end
    if not CheckPermission(cls, pre .. key, 4, true, true) then
        return;
    end
    if pre == "s" then
        property[1](sender,value);
        return;
    else
        property = ClassesReadable[cls][key];
        if property and not property[2] then
            if PropertyBehavior ~= 2 then
                if PropertyBehavior == 0 then
                    warn(("You can't write a read-only property. - %s"):format(key));
                elseif PropertyBehavior == 1 then
                    error((i18n"You can't write a read-only property. - %s"):format(key));
                end
                return;
            end
        end
    end
    -- Some objects may be created externally and have no 'all' table,
    -- so create one manually at this point.
    local all = ObjectsAll[sender];
    if nil == all then
        all = {};
        ObjectsAll[sender] = all;
    end
    all[key] = value;
end

---
---Generate a meta-table for an object (typically a table) generated by a pure lua class.
---
---@param cls table
---@param metas? table
---
local function MakeInternalObjectMeta(cls,metas)
    metas.__index = function (sender,key)
        return GetAndCheck(cls,sender,key);
    end;
    metas.__newindex = function (sender,key,value)
        SetAndCheck(cls,sender,key,value);
    end;
end

---
--- Retrofit userdata's meta-table to fit lua-class's hybrid inheritance pattern.
local function RetrofitExternalObjectMeta(cls,metas,forceRetrofit)
    if rawget(metas,__cls__) then
        return;
    end
    rawset(metas,__cls__,cls);
    -- Attempt to retrofit the meta-table.
    -- Only __index and __newindex will integrate the logic,
    -- the logic of other meta methods will be overwritten.
    for name,_ in pairs(Meta) do
        R_RetrofiteMetaMethod(cls,metas,name,forceRetrofit)
    end

    local index = Functions.SaveExternalIndex(metas);
    local newIndex = rawget(metas,"__newindex");
    local indexFunc = "function" == type(index);
    local newIndexFunc =  "function" == type(newIndex);
    rawset(metas,"__index",function(sender,key)
        local oCls = ObjectsCls[sender];
        if nil == oCls and forceRetrofit then
            ObjectsCls[sender] = cls;
            oCls = cls;
        end
        if oCls then
            local ret = GetAndCheck(oCls,sender,key);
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
        return nil;
    end);
    rawset(metas,"__newindex",function (sender,key,value)
        local oCls = ObjectsCls[sender];
        if nil == oCls and forceRetrofit then
            ObjectsCls[sender] = cls;
            oCls = cls;
        end
        if oCls then
            SetAndCheck(oCls,sender,key,value);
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

local function ClassGet(cls,key)
    if nil == key then return nil; end
    if BitsMap[key] then
        return Begin(Router,cls,key);
    end
    if key == handlers then
        return ClassesHandlers[cls];
    elseif key == friends then
        local fri = ClassesFriends[cls];
        if nil == fri then
            fri = {};
            ClassesFriends[cls] = fri;
        end
        return fri;
    end
    -- Check the properties first.
    local property = ClassesReadable[cls][key];
    if not CheckPermission(cls, (property and property[2] and "g" or "n") .. key, 3) then
        return;
    end

    if property then
        if property[2] then
            return property[1](cls);
        end
    else
        property = ClassesWritable[cls][key];
        if property and property[2] then
            if PropertyBehavior ~= 2 then
                if PropertyBehavior == 0 then
                    warn(("You can't read a write-only property. - %s"):format(key));
                elseif PropertyBehavior == 1 then
                    error((i18n"You can't read a write-only property. - %s"):format(key));
                end
                return nil;
            end
        end
    end
    local ret = ClassesAll[cls][key];
    if nil ~= ret then
        return ret;
    end
    ret = ClassesStatic[cls][key];
    if nil ~= ret then
        return ret[1];
    end
    ret = ClassesMembers[cls][key];
    if nil ~= ret then
        return ret;
    end
    return ClassesInherited[cls][key];
end

local function DestroySingleton(cls, val)
    if nil ~= val then
        error(i18n "The nil value needs to be passed in to destory the object.");
    end
    R_DestroySingleton(cls,val);
end

local function ClassSet(cls,key,value)
    if nil == key then return;end
    -- The reserved words cannot be used.
    if ReservedWord[key] then
        error((i18n"%s is a reserved word and you can't set it."):format(key));
    end
    local vKey = "n" .. key;
    if FinalClassesMembers[cls][vKey] then
        error((i18n"You cannot define final members again. - %s"):format(key));
    end

    if key == friends then
        if "table" ~= type(value) then
            error((i18n"%s reserved word must be assigned to a table."):format(key));
        end
        local fri = {};
        ClassesFriends[cls] = fri;
        for _,v in ipairs(value) do
            fri[v] = true;
        end
        return;
    end

    local vt = type(value);
    local isFunction = "function" == vt;

    if key == ctor or key == dtor then
        if not isFunction then
            error((i18n"%s reserved word must be assigned to a function."):format(key));
        end
        local isCtor = key == ctor;
        local ban = value == c_delete;
        local keyTable = isCtor and ClassesBanNew or ClassesBanDelete;
        keyTable[cls] = ban;
    end

    if key == __singleton then
        if not isFunction then
            error((i18n"%s reserved word must be assigned to a function."):format(key));
        end
        -- Register "Instance" automatically.
        cls[static][get][Instance] = function()
            return R_GetSingleton(cls,value);
        end;
        cls[static][set][Instance] = function(_,val)
            DestroySingleton(cls,val)
        end;
        -- Once register "__singleton" for a class,set permission of "new","delete" method to protected.
        local pms = ClassesPermissions[cls];
        local pm = pms[nNew][2];
        if pm & p_private == 0 then
            pms[nNew] = {cls,p_static | p_protected};
        end
        pms[nDelete] = {cls,p_protected};
        return;
    elseif key == __new then
        if not isFunction then
            error((i18n"%s reserved word must be assigned to a function."):format(key));
        end
        value = FunctionWrapper(cls,value);
        ClassesNew[cls] = value;
        return;
    elseif key == __delete then
        if not isFunction then
            error((i18n"%s reserved word must be assigned to a function."):format(key));
        end
        value = FunctionWrapper(cls,value);
        ClassesDelete[cls] = value;
        return;
    else
        local vPermisson = VirtualClassesPermissons[cls][vKey];
        if vPermisson then
            -- Check pure virtual functions.
            if not isFunction then
                error((i18n"%s must be overridden as a function."):format(key));
            elseif vPermisson ~= p_public then
                error((i18n"A different access qualifier is used when you override pure virtual functions. - %s"):format(key));
            end
            VirtualClassesMembers[cls][vKey] = nil;
        else
            local property = ClassesWritable[cls][key];
            if not CheckPermission(cls, (property and property[2] and "s" or "n") .. key, 3, true) then
                return;
            end
            if property then
                if property[2] then
                    property[1](cls,value);
                    return;
                end
            else
                property = ClassesReadable[cls][key];
                if property and property[2] then
                    if PropertyBehavior ~= 2 then
                        if PropertyBehavior == 0 then
                            warn(("You can't write a read-only property. - %s"):format(key));
                        elseif PropertyBehavior == 1 then
                            error((i18n"You can't write a read-only property. - %s"):format(key));
                        end
                        return;
                    end
                end
            end
        end

        if isFunction then
            -- Wrap this function to include control of access permission.
            value = FunctionWrapper(cls,value);
        end

        local meta = MetaMapName[key];
        if meta then
            local metas = ClassesMetas[cls];
            metas[meta] = value;
            ClassesPermissions[cls][vKey] = {cls,p_public};
            return;
        end
        local slot = ClassesStatic[cls][key];
        if slot and not isFunction then
            slot[1] = value;
        else
            DefineMember(cls,key,value,0,slot ~= nil);
            local pms = ClassesPermissions[cls];
            local entry = pms[vKey];
            if not entry or entry[1] ~= cls then
                pms[vKey] = {cls,slot and (p_public | p_static) or p_public};
            end
        end
    end
end

-- Keep the proxy empty so overrides are always wrapped for the declaring class.
local function MakeClassHandlersTable(cls,handlers)
    return setmetatable({},{
        __newindex = function(_,key,value)
            if "string" ~= type(key) then
                error(i18n "The name of handler function must be a string.");
            end
            if "function" ~= type(value) then
                error(i18n "Event handler must be a function.");
            end
            handlers[key] = FunctionWrapper(cls,value);
        end,
        __index = handlers,
        __pairs = function ()
            return pairs(handlers);
        end
    });
end

local function CreateClassTables(cls)
    local _,bases,handlers,members = R_CreateClassTables(cls);
    ClassesHandlers[cls] = MakeClassHandlersTable(cls,handlers);
    local all = {};
    ClassesAll[cls] = all;
    ClassesChildren[cls] = setmetatable({},WeakTable);
    ClassesPermissions[cls] = {};
    ClassesAllFunctions[cls] = setmetatable({},WeakTable);
    FinalClassesMembers[cls] = {};
    VirtualClassesMembers[cls] = {};
    VirtualClassesPermissons[cls] = {};

    return all,bases,handlers,members;
end

local function PushBase(cls,bases,base,handlers,members,meta)
    R_PushBase(cls,bases,base,handlers,members,meta);
    local pms = ClassesPermissions[base];
    if not pms then
        return;
    end

    -- A closure defined in any descendant may access protected members.
    ClassesChildren[base][cls] = true;
    for ancestor in pairs(Functions.ClassesBases[base]) do
        local children = ClassesChildren[ancestor];
        if children then
            children[cls] = true;
        end
    end

    local ctorPermission = pms[nCtor];
    if ClassesBanNew[base] or (ctorPermission and ctorPermission[2] & p_private ~= 0) then
        ClassesBanNew[cls] = true;
    end
    local dtorPermission = pms[nDtor];
    if ClassesBanDelete[base] or (dtorPermission and dtorPermission[2] & p_private ~= 0) then
        ClassesBanDelete[cls] = true;
    end

    Inherit(ClassesPermissions[cls],pms);
    Inherit(FinalClassesMembers[cls],FinalClassesMembers[base]);
    Inherit(VirtualClassesMembers[cls],VirtualClassesMembers[base]);
    Inherit(VirtualClassesPermissons[cls],VirtualClassesPermissons[base]);
    if ClassesFriends[base] then
        ClassesFriends[cls] = ClassesFriends[cls] or {};
        Inherit(ClassesFriends[cls],ClassesFriends[base]);
    end
end

local function CreateClassObject(...)
    local obj,all = R_CreateClassObject(...);
    if (nil ~= obj) and rawequal(obj,all) then
        all = ObjectsAll[obj];
        if nil == all then
            all = {};
            ObjectsAll[obj] = all;
        end
    end
    return obj,all;
end

local function CallDestructor(obj,cls,del,permission)
    if permission and permission[2] & p_private ~= 0 then
        local aCls = AccessStack[#AccessStack];
        local friends = ClassesFriends[cls];
        if aCls ~= cls and (not friends or (not friends[aCls] and not friends[NamedClasses[aCls]])) then
            error((i18n"Attempt to access private members outside the permission. - %s"):format(dtor));
        end
    end
    del(obj);
end

local function CascadeDelete(obj,cls)
    local del = ClassesAll[cls][dtor];
    if del then
        CallDestructor(obj,cls,del,ClassesPermissions[cls][nDtor]);
    end
    for _,entry in ipairs(ClassesDestructors[cls]) do
        CallDestructor(obj,entry[1],entry[2],entry[3]);
    end
end

local function CallDel(self)
    CascadeDelete(self,self[is]());
    DeathMark[self] = true;
    ObjectsAll[self] = nil;
end

local function CreateClassDelete(cls)
    return function (self)
        if ClassesBanDelete[cls] then
            error(i18n"The class/base classes destructor is not accessible.");
        end
        CascadeDelete(self,cls);
        local d = ClassesDelete[cls];
        if d then
            d(self);
        else
            ("userdata" == type(self) and d_setmetatable or setmetatable)(self,nil);
        end
        DeathMark[self] = true;
        ObjectsAll[self] = nil;
    end;
end

local function AttachClassFunctions(cls,_is,_new,_delete)
    local all = ClassesAll[cls];
    local static = ClassesStatic[cls];
    local pms = ClassesPermissions[cls];
    all[is] = _is;
    pms["n" .. is] = {cls,p_public};
    -- In debug mode,the "new" method is public and static.
    static[new] = {FunctionWrapper(cls,_new)};
    pms[nNew] = {cls,p_public | p_static};

    all[delete] = FunctionWrapper(cls,_delete);
    pms[nDelete] = {cls,p_public};
end

Functions.RetrofitExternalObjectMeta = RetrofitExternalObjectMeta;
Functions.MakeInternalObjectMeta = MakeInternalObjectMeta;
Functions.PushBase = PushBase;
Functions.CreateClassTables = CreateClassTables;
Functions.CreateClassObject = CreateClassObject;
Functions.ClassSet = ClassSet;
Functions.ClassGet = ClassGet;
Functions.CallDel = CallDel;
Functions.CreateClassDelete = CreateClassDelete;
Functions.AttachClassFunctions = AttachClassFunctions;
Functions.DestroySingleton = DestroySingleton;

return Functions;
