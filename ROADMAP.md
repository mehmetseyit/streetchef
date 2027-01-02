# Street Chef Roadmap

A living street and a chef with a temper: every day brings people you recognise, something
unexpected, and a reason to play one more day.

This follows the six-stage plan approved on 27 December 2026. It replaces the "zero-stress" rule of the
[design spec](street_chef_comprehensive_game_design_technical_specification.md) with comic chaos,
but there is still no game over. Where the two disagree, this file counts.

| Stage | Status |
|---|---|
| 1. Living street | Done |
| 2. New people | Done |
| 3. Full menu and cooking | Done |
| 4. Conversations and the chef's temper | Done, built before stage 3 |
| 5. Special visitors and surprises | **Next** |
| 6. Balance, sound and polish | Not started |

Each stage ends playable and tested, and then waits until it has been played by hand.

## 1. Living street (done)

- [x] Bigger street with a side street, standing tables, benches and light from sunrise to night
- [x] Walking crowd and a queue, with up to three orders open at once
- [x] 24-minute day in four parts, saved as each part begins
- [x] English and Turkish; a new language only needs its own folder of text files
- [x] Low graphics level, aiming for 60 fps on a laptop

## 2. New people (done)

- [x] About 70 types of people with mix-and-match bodies, faces, hair and clothes
- [x] 19 kinds of groups that order together on one ticket
- [x] Eating and socialising around the cart
- [x] Realistic bodies and recorded human movement that suits each type

**Extra, not in the original plan: daily events you can see.** They last all day, also after saving and continuing.

- [x] Rain: wet streets, umbrellas, 15% fewer people and orders for toasted buns (+$3)
- [x] Festival: bunting, balloons and 50% more tourists
- [x] Wholesale market: crates and discount signs, 25% off in the evening shop

## 3. Full menu and cooking (done)

- [x] Morning dishes: eggs, menemen, simit, gözleme, toasts, yogurt and fruit
- [x] Drinks: Turkish tea, coffee, fresh orange juice, green smoothie
- [x] 6 sausages, julienne ribeye, 6 sandwich breads, 9 sauces and 12 greens and toppings
- [x] Start with a few dishes and unlock the rest in the evening shop, one by one
- [x] Each ingredient has its own cooking time, half of the real one: for example bread 30 seconds,
      hot dog sausage 2½ minutes, menemen 4 minutes
- [x] Caramelised onions as one big batch for the day
- [x] Grill with 12 places (8 at the start) and a warm zone, to cook ahead for the rush
- [x] Food that needs flipping; slower items stay perfect for longer
- [x] Rainy-day toaster fitted to the new times, with customers coming a little more slowly
- [x] Food lives in `data/food.json`, like people and events
- [x] Each type of customer has its own habits, and squads order the same for everybody
- [x] Old saves are converted

## 4. Conversations and the chef's temper (done)

- [x] Chat while the food cooks: you pick replies, and customers remember them
- [x] Needs, moods and memory for customers, with written lines in both languages, all offline
- [x] Good streak: knife and spatula stunts, dancing in the street with four different dances, jokes, bigger tips and a growing crowd
- [x] Conversations of two or three rounds that stay on one subject, and follow-ups on later visits
- [x] The customer who is talking has a coloured outline, a speech bubble with their number and name, and a lit order card
- [x] Bad streak: grumbling, bleeped curses and flying utensils
- [x] Anger meter: when it is full you can throw, kick or calm down; wait too long and he snaps on his own
- [x] Trolls who can get a tomato in the face or be kicked off the street
- [x] Fans who come to watch, take photos and flirt
- [x] Police who like the chef and swap jokes with him
- [x] Short outside camera shots for big stunts, throws and kicks

The sounds are simple generated ones for now; voices and recorded sounds come in stage 6.

## 5. Special visitors and surprises (next)

- [ ] 24 named regulars with their own stories, including former students who bring their kids
      and officers who are old friends
- [ ] Rare visitors: a hungry homeless person, a generous millionaire, a mafia boss with a special request
- [ ] About 20 surprises, such as a sausage-stealing dog, a rival cart, a proposal or a dance-off,
      never the same on consecutive days
- [ ] Customer album, streaks, new recipes and a teaser for tomorrow

## 6. Balance, sound and polish

- [ ] Prices and difficulty
- [ ] Made-up babble voices and hummed songs
- [ ] Recorded cooking sounds, more music, and street and rain ambience
- [ ] Graphics levels above Low, up to much richer detail, light and shadows
- [ ] Speed tuning

## Tone and limits

- Violence stays slapstick. Flirting involves adults only and stays mild.
- The chef is always loving, encouraging and generous with children and teenagers, whatever his mood.
- Body size is never the joke. Homeless visitors are people with names and stories, not the joke either.
- No real-money or daily-login tricks.

## Ideas, not planned yet

**From the design spec**

- Gamepad support, key rebinding and video options
- Splash screen, short intro, credits screen and PC builds for Steam and itch.io
  (the credits are required before release, see `art/source/CREDITS.md`)
- Vintage Floral awning and Distressed White Chalk wood finish
- Squeeze dispensers that make saucing faster, not only dearer

**For the people**

- Swaying hair, skirts and coats; real running for joggers and children
- Raincoats and winter clothes, tattoos, piercings and more beards
- Turkish touches: football shirts, a simit seller, wedding guests
- Couples holding hands, parents with prams, people walking dogs
