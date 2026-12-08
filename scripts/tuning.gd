class_name Tuning
extends RefCounted
## All the feel numbers in one place.

const BALL_RADIUS := 0.5

# Sticks. Everyone starts with the wooden stick and can buy the rest.
# speed = launch speed at full power (m/s), angle = launch angle (degrees),
# wobble = how far a shoved swing sprays the shot sideways.
const STICK_WOOD := 0
const STICK_PAN := 1
const STICK_BAT := 2
const STICK_CUE := 3
const STICK_CANNON := 4
const STICKS := [
	{"name": "Wooden stick", "blurb": "does a bit of everything", "speed": 30.0, "angle": 28.0, "wobble": 1.0, "price": 0},
	{"name": "Frying pan", "blurb": "high lob over anything", "speed": 24.0, "angle": 58.0, "wobble": 1.0, "price": 40},
	{"name": "Baseball bat", "blurb": "long and low, rolls for miles", "speed": 44.0, "angle": 11.0, "wobble": 1.4, "price": 60},
	{"name": "Pool cue", "blurb": "dead straight: shrugs off a shove", "speed": 16.0, "angle": 0.0, "wobble": 0.25, "price": 30},
	{"name": "Cannon", "blurb": "absurdly far, absurdly wild, and it kicks", "speed": 58.0, "angle": 30.0, "wobble": 2.2, "price": 120},
]
const CANNON_RECOIL := 12.0
const PUTT_SPEED_MULT := 0.65     # on the green a stick hits flat and softer
const LOFT_RATE := 0.9            # how fast W/S raise and lower the shot (full range per second)
const LOFT_STEP := 0.1            # one notch of the scroll wheel
const WHEEL_POWER := true         # the itch build: the wheel sets the power instead of the loft
const WHEEL_POWER_STEP := 0.05    # ...this much a notch
const PUTTING_LOFT_MAX := 0.5     # on putting holes you can hop a wall, not clear the lawn
# Walls give a proper mini golf rebound. Anything steeper than this counts as a wall.
const WALL_BOUNCE := 0.75
const WALL_NORMAL_Y := 0.5
const PREVIEW_AFTER_WALL := 4.0   # metres of path shown past the first wall
const CUE_PUTT_MULT := 0.8        # the cue is already flat so it keeps more

# Ball abilities, bought in the shop. Each one works once a hole.
const ABILITY_GLUE := 0
const ABILITY_TURBO := 1
const ABILITIES := [
	{"name": "Glue", "icon": "res://assets/ui/shop/glue.svg", "blurb": "Stick to the next wall you hit. Not near the cup.", "price": 15},
	{"name": "Turbo lean", "icon": "res://assets/ui/shop/turbo_lean.svg", "blurb": "Lean twice as hard for 2.5 seconds.", "price": 10},
]
const ABILITY_USES := 1
const GLUE_CUP_CLEAR := 3.0       # glue won't go on this close to the cup
const TURBO_LEAN_MULT := 2.3      # ROLL_LEAN 0.7 -> 1.6
const TURBO_TIME := 2.5

# Cue abilities, the shooter's side of the shop. Each one is a thing you swing
# instead of the club. Right click picks one, the swing uses it up. Each one
# works once a hole.
const CUE_LOCKDOWN := 0
const CUE_GROUNDED := 1
const CUE_FREE := 2
const CUE_ABILITIES := [
	{"name": "Pool cue", "icon": "res://assets/ui/shop/pool_cue.svg", "blurb": "Hits dead straight. The ball can't steer.", "price": 25},
	{"name": "Baseball bat", "icon": "res://assets/ui/shop/baseball_bat.svg", "blurb": "Knocks the bounce out. No jumping.", "price": 25},
	{"name": "Frying pan", "icon": "res://assets/ui/shop/frying_pan.svg", "blurb": "A free shot. It doesn't count.", "price": 30},
]

# Every ball can jump once a shot (on the ground or in the air). The shop
# sells more.
const JUMP_SPEED := 5.0          # about 1.3 m up, roughly a wall
const JUMPS_BASE := 1
const EXTRA_JUMP := {"name": "Spare jump", "icon": "res://assets/ui/shop/spare_jump.svg", "blurb": "One more jump every shot.", "price": 20}
const EXTRA_JUMPS_MAX := 1
const BOING_SPEED := 14.0
const ROLE_TIPS := false          # the how-to popups at the start of a round, off for the itch build
const SHOP_OPEN := true
const START_POINTS := 0           # nothing to spend until you've scored
const SHOP_FIRST := true          # the demo: the shop opens before hole 1 as well
const SHOP_BUYS := 2              # most things one player can buy per visit
const STICKS_FOR_SALE := false    # the itch build sells cue abilities instead of sticks
const BALL_SPIN := false          # holding a direction as you're hit puts spin on it, off for the itch build
const BALL_POSES := false         # the ball's Q/E poses, off for the itch build
const SHARED_KEYBOARD := true     # the itch build: the ball always has WASD and the swing the mouse, not just in the browser

# Hole modifiers. From round 2 on a round might get one.
const MOD_NONE := 0
const MOD_LOW_GRAVITY := 1
const MOD_GALE := 2
const MOD_ICE := 3
const MOD_NIGHT := 4
const MODIFIERS := [
	{"name": "", "blurb": ""},
	{"name": "LOW GRAVITY", "blurb": "everything floats"},
	{"name": "GALE", "blurb": "the wind is howling"},
	{"name": "ICE", "blurb": "the whole course has frozen over"},
	{"name": "NIGHT GOLF", "blurb": "bring a torch"},
]
const MODIFIER_CHANCE := 0.0      # no twists (night golf, ice...) in the itch build
const LOW_GRAVITY_SCALE := 0.45
const GALE_ACCEL := 3.5            # m/s^2 on the ball in the air
const ICE_DAMP_SCALE := 0.3

# The ball player's poses. air_damp = drag in flight, roll_mult scales ground
# drag, bounce = physics bounce, steer = air control (m/s^2).
const POSE_TUCK := 0
const POSE_STARFISH := 1
const POSE_PLANK := 2
const POSES := [
	{"name": "Tuck", "blurb": "rolls far, bounces", "air_damp": 0.02, "roll_mult": 0.6, "bounce": 0.35, "steer": 10.0},
	{"name": "Starfish", "blurb": "floats, steers, stops dead", "air_damp": 0.55, "roll_mult": 2.2, "bounce": 0.08, "steer": 22.0},
	{"name": "Plank", "blurb": "skips on water", "air_damp": 0.12, "roll_mult": 1.4, "bounce": 0.22, "steer": 12.0},
]

# Ground drag per zone while the ball is touching something.
const ZONE_DAMP := {"tee": 0.8, "fairway": 0.8, "green": 0.6, "rough": 3.0, "sand": 7.0, "ob": 2.0,
	"jam": 12.0, "butter": 0.15, "spoon": 0.1}

# Swing: hold to draw the club back (the power goes up and stops at full),
# let go to swing. The shot goes where the dotted line says.
const POWER_RATE := 0.8           # meter per second, pulling back with keys or a stick
const PULL_PER_PX := 0.0035       # pulling back with the mouse
const CURVE_ACCEL := 6.0          # m/s^2 sideways when a shove or a rushed swing hooks it
const WHIFF_POWER := 0.08         # below this you just hit the ball in the face
const ROLL_CURVE := 1.5           # rolled shots ease in (power^this) so short putts aren't a twitch
const AIM_SPEED_SLOW := 18.0      # keys start slow for fine aiming...
const AIM_SPEED_DEG := 80.0       # ...and speed up the longer you hold them
const AIM_RAMP_TIME := 0.6
const MOUSE_AIM_DEG_PER_PX := 0.12
const CHARGE_AIM_SCALE := 0.3     # while pulling back, sideways only nudges the aim this much
const DOWNSWING_TIME := 0.12      # let go to contact
const SWING_SOUND_PEAK := 0.158   # seconds into swing.wav where the whoosh is loudest

# The hit. All of this is only how it looks and sounds on each screen: the
# shot itself is already decided by then.
const HITSTOP_BASE := 0.06        # the striker and camera hold still this long...
const HITSTOP_POWER := 0.06       # ...plus this much more at full power
const HITSTOP_CANNON := 0.04
const PUNCH_BASE := 0.4           # metres the camera jolts back
const PUNCH_POWER := 0.6
const SHAKE_POWER := 0.12

# Going in. Confetti, the flag jumps, the points fly to the corner, and only
# then does the round card come up.
const SINK_BEAT := 1.4            # seconds before the round card
const SINK_HOLD := 0.08           # the camera holds still this long as it drops...
const SINK_HOLD_ACE := 0.15       # ...or this long for a hole in one
const POINTS_FLY_TIME := 0.85     # cup to corner
const BALL_GLANCE := 1.3          # the ball looks at the hitter this long as a turn starts
const FOV_KICK_BASE := 4.0        # degrees
const FOV_KICK_POWER := 10.0
const FOV_SPEED := 8.0            # wider at speed, from FOV_SPEED_FROM m/s...
const FOV_SPEED_FROM := 12.0
const FOV_SPEED_RANGE := 12.0     # ...to full this much faster
const FOV_SPEED_BALL := 4.0       # the ball's own view widens less
const SPEED_LINES_FROM := 13.0    # m/s, a good hard hit and up
const SPEED_LINES_FULL := 22.0
const TRAIL_TIME := 0.45          # seconds of path behind the ball
const TRAIL_WIDTH := 0.5
const TRAIL_MIN_SPEED := 8.0
const POWER_HOT := 0.9            # the meter turns orange past this
const METER_HELP_SWINGS := 3      # the meter explains itself this many times

# A swing that gets shoved comes off weak, sprays and tumbles.
const MISHIT_MULT := 0.78
const MISHIT_YAW_JITTER := 14.0   # degrees, times the stick's wobble
const MISHIT_SPIN := 25.0         # rad/s, random axis

# Spin: the direction the ball holds as it's hit. Left/right curves the
# flight, forward is topspin (runs on after landing), back is backspin (checks).
const SPIN_POWER := 0.7
const SPIN_POWER_MISHIT := 0.35
const SPIN_LATE := 0.2            # seconds after the hit a slow connection's spin still counts
const SPIN_CURVE := 5.0           # m/s^2 sideways at full spin
const TOPSPIN_KEEP := 1.4         # flat speed kept on the first bounce
const BACKSPIN_KEEP := -0.35      # negative rolls it back towards where it came from

# Pinging: the ball marks a spot for everyone, since only the ball sees the flag.
const PING_TIME := 5.0
const PING_COOLDOWN := 1.0
const PING_NEAR := 10.0           # how far ahead the ball's camera looks, pitched down...
const PING_FAR := 160.0           # ...and pitched all the way up

# Flight and landing.
const AIR_STAMINA := 2.4          # seconds of steering per shot
const AIR_STEER_MIN_SPEED := 3.0  # air steering can always get a slow ball up to this
const ROLL_LEAN := 0.7            # leaning turns a roll this much (per second), the whole way
const ROLL_LEAN_MIN_SPEED := 3.0  # ...and turns it like it's still going this fast near the end
const LEAN_TILT_DEG := 20.0        # how far the ball tips over while it leans
const LEAN_SHOUT_TIME := 0.5      # lean this long on one shot and it counts in the stats
const LEAN_SHOUT_DIST := 3.0      # ...as long as it went further than a tap-in
const GRAB_MAX_TIME := 3.0
const REST_SPEED := 0.35
const REST_TIME := 0.6
const MAX_FLIGHT_TIME := 25.0
const HARD_HIT_DV := 22.0
const SKIP_MIN_SPEED := 7.0
const SKIP_KEEP := 0.8
const SKIP_MIN_UP := 3.0
const HOLE_RADIUS := 0.85
const HOLE_MAX_SPEED := 4.0

# Crawling to a better lie costs a stroke.
const CRAWL_SPEED := 1.6
const CRAWL_MAX := 3.0

const DIGNITY_START := 100
const DIGNITY_WATER := 12
const DIGNITY_SAND := 5
const DIGNITY_OOF := 6
const DIGNITY_WHIFF := 15
const DIGNITY_CRAWL := 8

# Party rules.
const STROKE_CAP := 8             # the round's over if it isn't in by then
# Scoring goes off the hole's par.
const POINTS_PAR := 80            # the sinker's points for getting it in on par...
const POINTS_UNDER_PAR := 20      # ...plus this for every shot under par...
const POINTS_OVER_PAR := 15       # ...less this for every shot over. The ball gets it, in or not.
const POINTS_SINK_MIN := 30       # sinking it is always worth at least this
const POINTS_BALL_IN := 20        # the ball's bonus for going in, so it wants in, just late
const TURN_TIME := 20.0
const ROUND_END_PAUSE := 4.0
const REGROUP_DISTANCE := 25.0    # golfers further away than this get moved up
const REGROUP_RADIUS := 8.0

# Golfers on foot, and shoving.
const WALK_SPEED := 6.0
const SPRINT_SPEED := 10.0
const GRAVITY := 20.0
const SHOVE_RANGE := 4.0
const SHOVE_COOLDOWN := 4.0
const SHOVE_KNOCKBACK := 7.0
const SHOVE_MISHIT_JITTER := 35.0  # degrees, shoved mid-swing
const SHOVE_AIM_JITTER := 30.0     # degrees, shoved while aiming
const SHOVE_STAGGER := 1.5         # seconds before the striker can swing again

# Network.
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 8
const SNAPSHOT_HZ := 30.0
const SNAPSHOT_DELAY := 0.08     # clients show the ball this far behind, so they only ever interpolate
