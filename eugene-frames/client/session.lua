---@alias SessionKind 'placement'|'move'|'carryPlacement'|'editor'|'view'|'shop'|'admin'

Session = {
    ---@type SessionKind?
    current = nil,
}

---@param kind SessionKind
---@return boolean
function Session.Begin(kind)
    if Session.current == 'view' and kind ~= 'view' then
        Viewer.Stop()
    end

    if Session.current then
        Notify('error.placement_active', 'error')
        return false
    end

    if Carry.IsCarrying() and kind ~= 'carryPlacement' then
        Notify('error.carrying', 'error')
        return false
    end

    Session.current = kind
    return true
end

---@param kind SessionKind
function Session.End(kind)
    if Session.current == kind then
        Session.current = nil
    end
end

---@return boolean
function Session.IsIdle()
    return Session.current == nil
end
