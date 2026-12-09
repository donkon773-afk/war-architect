/*
    Australia 2038: Fractured Nation — shared record layouts.

    Every persistent record is a plain array addressed through these indices,
    so the state serializes directly into profileNamespace and the pure
    functions run unchanged in SQF-VM tests.
*/

#define A38_SAVE_VERSION 2
#define A38_SAVE_KEY "A38_CAMPAIGN_V3"
#define A38_SAVE_KEY_PREV "A38_CAMPAIGN_V3_PREV"
#define A38_PAYLOAD_SIZE 8

// Engine-independent side indices (not BIS sideID values)
#define SIDE_W 0
#define SIDE_E 1
#define SIDE_G 2

// Sector record
#define S_ID 0
#define S_NAME 1
#define S_REGION 2
#define S_POS 3
#define S_RADIUS 4
#define S_OWNER 5
#define S_CONTROL 6
#define S_STATE 7
#define S_VALUE 8
#define S_SUPPLY 9
#define S_CIVGOV 10
#define S_INFRA 11
#define S_LINKS 12
#define S_OBJECTS 13
#define S_INTEL 14
#define S_FORT 15
#define S_THREAT 16
#define S_HUB 17
#define S_SEALINKS 18
#define S_COUNT 19

// Persistent formation (virtual or physical)
#define F_ID 0
#define F_FACTION 1
#define F_SIDE 2
#define F_TYPE 3
#define F_STR 4
#define F_MAX 5
#define F_READY 6
#define F_MORALE 7
#define F_AMMO 8
#define F_FUEL 9
#define F_SUPPLY 10
#define F_POS 11
#define F_SECTOR 12
#define F_DEST 13
#define F_ORDER 14
#define F_CMD 15
#define F_EXP 16
#define F_CONTACT 17
#define F_PHYS 18
#define F_ALIVE 19
#define F_COUNT 20

// Strategic command
#define C_SIDE 0
#define C_NAME 1
#define C_RESERVE 2
#define C_ARRIVALS 3
#define C_PAUSE 4
#define C_ATTACKS 5
#define C_HQ 6
#define C_LOSSES 7
#define C_NEXTID 8
#define C_COUNT 9

// Political state
#define P_GOVSUP 0
#define P_SEPSUP 1
#define P_WSTAB 2
#define P_ESTAB 3
#define P_ESCAL 4
#define P_CIVIL 5
#define P_DESTR 6
#define P_LEGGOV 7
#define P_LEGSEP 8
#define P_NEGOT 9
#define P_WUNITY 10
#define P_EUNITY 11
#define P_RELATIONS 12
#define P_INTENSITY 13
#define P_COUNT 14

// Campaign meta
#define M_VERSION 0
#define M_ID 1
#define M_SAVES 2
#define M_NOW 3
#define M_DATE 4
#define M_OPNEXT 5
#define M_COUNT 6

// Physical record: [formationId, groups, vehicles, spawnedMen, strengthAtSpawn]
#define PH_FID 0
#define PH_GROUPS 1
#define PH_VEHICLES 2
#define PH_SPAWNED 3
#define PH_STR 4

// Military operation
#define OP_ID 0
#define OP_CAT 1
#define OP_KIND 2
#define OP_TITLE 3
#define OP_DESC 4
#define OP_SECTOR 5
#define OP_POS 6
#define OP_UNITS 7
#define OP_START 8
#define OP_DEADLINE 9
#define OP_STATE 10
#define OP_PLAYERS 11
#define OP_IMPORTANCE 12
#define OP_DIFFICULTY 13
#define OP_RESULT 14
#define OP_INITIATOR 15
#define OP_DATA 16
#define OP_RANK 17
#define OP_COUNT 18

// Story state
#define ST_FIRED 0
#define ST_CHAINS 1
#define ST_EVIDENCE 2
#define ST_OUTCOME 3
#define ST_HOLD 4
#define ST_TRUCE 5
#define ST_COUNT 6

// Player record: [uid, [posATL, dir, loadout, origin], points, rank]
#define PL_UID 0
#define PL_STATE 1
#define PL_POINTS 2
#define PL_RANK 3

#define RANK_POINTS [0, 100, 250, 450, 700, 1000, 1400]
#define RANK_NAMES ["пехотинец", "командир отделения", "разведчик", "экипаж бронетехники", "пилот", "офицер связи", "командир тактической группы"]

#define MOBILE_TYPES ["INF","MOT","MECH","ARM"]
#define VEHICLE_TYPES ["MOT","MECH","ARM","LOG","AIR"]

#define TYPE_FACTOR(t) (switch (t) do {case "INF": {1}; case "MOT": {1.3}; case "MECH": {2}; case "ARM": {3}; case "AIR": {2.5}; case "LOG": {0.2}; case "GAR": {1.2}; default {1};})
// Strategic movement speed in map metres per simulated second
#define TYPE_SPEED(t) (switch (t) do {case "INF": {1.2}; case "GAR": {1}; case "MOT": {6}; case "MECH": {5}; case "ARM": {4}; case "LOG": {5}; case "AIR": {40}; default {1};})

#define REL(rels,a,b) (((rels) select (a)) select (b))
