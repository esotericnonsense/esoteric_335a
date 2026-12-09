esoteric_fortified = {}
esoteric_fortified.cfg = {
    PALADIN_BY_NAME = {
        ["PaladinOne"] = {
            "Blessing of Sanctuary",
            "Blessing of Kings",
            "Blessing of Wisdom",
            "Blessing of Might",
        },
        ["PaladinTwo"] = {
            "Blessing of Sanctuary",
            "Blessing of Kings",
            "Blessing of Wisdom",
            "Blessing of Might",
        },
    },
    PALADIN_DEFAULT = {
        "Blessing of Sanctuary",
        "Blessing of Kings",
        "Blessing of Wisdom",
        "Blessing of Might",
    },
    PALADIN_AURA_BY_NAME = {
        ["PaladinOne"] = "Devotion Aura",
        ["PaladinTwo"] = "Devotion Aura",
    },
    PALADIN_AURA_DEFAULT = "Devotion Aura",
    PALADIN_SEAL = {
        "Seal of Corruption",
        "Seal of Vengeance",
        "Seal of Command",
        "Seal of Righteousness",
    },

    -- righteous fury. default is false.
    PALADIN_RF_BY_NAME = {
        ["PaladinOne"] = true,
        ["PaladinTwo"] = true,
    },

    BANTER = true, -- Levitate / Slow Fall / Unending Breath
    BANTER_IN_GROUP = true, -- ...also on your own party members
    REBUFF_AT = 0.30, -- rebuff below 30% of the duration we have seen
    REBUFF_AT_STACKS = 0.50, -- rebuff below 50% of the stacks we have seen
    RETRY_AFTER = 3, -- seconds to skip a target/spell pair after a bad cast
}
