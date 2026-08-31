--!strict
-- The GHOST pool (DESIGN.md amendment, 2026-08-31): answers written by ACTUAL
-- HUMANS, one bucket per prompt. In a no-bot round the extra seat is filled
-- from here, so "no bot this round" honestly means "every answer on the board
-- was written by a person".
--
-- FILL RULES (phase 1 — hand-written):
--   * Write answers YOURSELF, genuinely answering the prompt. No AI, no
--     imitating anyone. The pool's whole value is that it is the real thing.
--     (That includes Claude: assistant-written answers are machine-written by
--     definition and would poison the pool.)
--   * 6-8 per prompt is enough to ship. Short is fine; boring is fine — real
--     answers are mostly boring, and that IS the camouflage.
--   * Stay under 60 chars (Config.MaxAnswerLength).
--
-- Until a prompt's bucket has entries the server falls back to the generated
-- AnswerBank for that prompt's ghost rounds and warns once — playable, but
-- the no-bot read is a coin flip there, so fill these before judging step 2.

return {
	["worst thing to microwave"] = {
	},
	["you get one superpower but it has to be useless. what is it"] = {
	},
	["worst possible name for a dog"] = {
	},
	["you're stuck in an elevator for 6 hours. what one item do you want"] = {
	},
	["what's the worst topping to put on pizza"] = {
	},
	["invent a new school subject"] = {
	},
	["worst advice you could give someone on their first day of a job"] = {
	},
	["you have to fight one animal to the death. pick the easiest one"] = {
	},
	["what would you name a country if you started one"] = {
	},
	["the vending machine is free but only one item. what do you take"] = {
	},
	["worst thing to hear your pilot say over the intercom"] = {
	},
	["you can rename one color. which one and what's it called now"] = {
	},
	["worst possible name for a cruise ship"] = {
	},
	["you get a pet dragon but it's the size of a hamster. what do you name it"] = {
	},
	["your pet can talk for one day. what's the first thing it says"] = {
	},
	["worst thing to bring to show and tell"] = {
	},
	["you can make one new school rule. what is it"] = {
	},
	["worst excuse for skipping homework"] = {
	},
	["worst superpower to have during a test"] = {
	},
	["worst flavor for a birthday cake"] = {
	},
	["you can only eat one snack forever. what is it"] = {
	},
	["worst thing to put in a smoothie"] = {
	},
	["worst thing to find in your soup"] = {
	},
	["worst animal to keep as a pet"] = {
	},
	["give a goldfish the scariest name possible"] = {
	},
	["you're a bird for a day. first thing you do"] = {
	},
	["you invent one new emoji. what is it"] = {
	},
	["worst username for a pro gamer"] = {
	},
	["your phone can only keep one app. which one"] = {
	},
	["worst thing to send in the family group chat"] = {
	},
	["worst chore to be stuck with forever"] = {
	},
	["you can ban one rule at home. which one"] = {
	},
	["you can teleport but only one foot at a time. first move"] = {
	},
	["the wifi only works if you give up one item forever. what is it"] = {
	},
	["you can turn into any object for a day. pick one"] = {
	},
	["worst name for a superhero"] = {
	},
	["worst mascot for a sports team"] = {
	},
}
