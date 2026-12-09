esoteric_shelf = {}
esoteric_shelf.cfg = {
    -- location of the frame onscreen
    X = -2,
    Y = 18,
    COLS = 4, -- columns in each section
    ICON_SIZE = 36, -- icon size in pixels
    PAD = 0, -- frame padding
    GAP = 1, -- pixels between icons
    SECTION_GAP = 18, -- vertical space between the emotes and actions

    -- opacity
    ALPHA_IDLE = 0.50, -- nothing targeted, mouse nowhere over the deck
    ALPHA_TARGET = 0.90, -- you have a target, but aren't touching the deck
    ALPHA_FRAME = 0.90, -- mouse is over the deck
    ALPHA_HOVER = 1.00, -- mouse is over that individual button

    FONT_SIZE = 10,

    -- Blend-in/out speed.  Alpha moves this fraction per second of elapsed time;
    -- at 60 fps ~3 frames are needed to cover most of the distance.
    FADE_RATE = 10,

    EMOTES = {
        { "cheer", "CHEER", "INV_Misc_Horn_01" },
        { "hello", "HELLO", "INV_Letter_15" },
        { "wave", "WAVE", "INV_Gauntlets_05" },
        { "bye", "BYE", "Spell_Nature_AstralRecal" },

        { "flirt", "FLIRT", "Spell_Shadow_SoothingKiss" },
        { "kiss", "KISS", "INV_ValentinesCard01" },
        { "whist", "WHISTLE", "Ability_Hunter_BeastCall" },
        { "joke", "JOKE", "INV_Misc_Toy_07" },

        { "dance", "DANCE", "INV_Misc_Drum_01" },
        { "congr", "CONGRATULATE", "Achievement_General" },
        { "thank", "THANK", "INV_Misc_Gift_01" },
        { "yw", "YW", "INV_Misc_Gift_02" },

        { "yes", "NOD", "Spell_ChargePositive" },
        { "no", "NO", "Spell_ChargeNegative" },
        { "beg", "BEG", "INV_Misc_Coin_01" },
        { "bored", "BORED", "INV_Misc_PocketWatch_01" },

        { "sit", "SIT", "INV_Misc_Food_15" },
        { "sleep", "SLEEP", "Spell_Nature_Sleep" },
        { "laugh", "CACKLE", "Spell_Shadow_Possession" },
        { "cry", "CRY", "Spell_Frost_Frostbolt02" },

        { "sigh", "SIGH", "Spell_Frost_Wisp" },
        { "yawn", "YAWN", "Spell_Nature_Sleep" },
        { "gloat", "GLOAT", "INV_Crown_01" },
        { "taunt", "TAUNT", "Spell_Nature_Reincarnation" },

        { "threa", "THREATEN", "Spell_Shadow_PsychicScream" },
        { "roar", "ROAR", "Ability_Druid_DemoralizingRoar" },
        { "chick", "CHICKEN", "Spell_Magic_PolymorphChicken" },
        { "moo", "MOO", "INV_Drink_Milk_05" },

        { "train", "TRAIN", "INV_Misc_Book_09" },
        { "drink", "DRINK", "INV_Drink_05" },
        { "attac", "ATTACKMYTARGET", "INV_Sword_04" },
        { "help", "HELPME", "INV_Misc_Bell_01" },

        { "heal", "HEALME", "Spell_Holy_FlashHeal" },
        { "flee", "FLEE", "Ability_Rogue_Sprint" },
        { "incom", "INCOMING", "Ability_Hunter_MarkedForDeath" },
        { "charg", "CHARGE", "Ability_Warrior_Charge" },

        { "wait", "WAIT", "Spell_Nature_TimeStop" },
        { "oom", "OOM", "Spell_Frost_ManaRecharge" },
        { "fire", "OPENFIRE", "Ability_Marksmanship" },
        { "follo", "FOLLOW", "Ability_Tracking" },

        -- { "spit", "SPIT", "Spell_Nature_CorrosiveBreath" },
        -- { "rude", "RUDE", "INV_Gauntlets_04" },
        -- { "rasp", "RASP", "Ability_Warrior_WarCry" },
    },
}
