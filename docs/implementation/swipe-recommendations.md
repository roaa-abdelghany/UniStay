# F10. Recommendations as a swipeable card deck

Read [README.md](README.md) and the "For every card" section of [finish.md](finish.md) first. Earlier work is in
the tree, uncommitted. Keep it.

## The owner's request

One block on the student Home screen. The best recommendation is the front card; the next ones are stacked behind
it. Swiping the front card left or right refuses it, and the refusal changes the recommendation weights. Undo and
redo are controls, not a message at the bottom of the screen. Everything is animated and looks modern.

The owner's sketch: a large front card ("Main") with the edge of a second card showing behind it, offset up and
towards the end side.

```
        +-----------+
   +----|---------+ |
   |    +---------|-+
   |     Main     |
   |              |
   +--------------+
```

## What to build

It replaces the current layout of the Smart Recommendations section (one large card and two rows). The section
title and "Why these?" stay.

1. **Deck.** The front card shows what the large card shows now: photo, save heart, match and reason chips,
   title, price, distance and walking time, rating, "Verified landlord" and "Inspected" badges. Up to two cards
   peek out behind it as in the sketch: shifted up and towards the end side, a little smaller, with a soft
   shadow. Mirrored in right to left. The deck draws from a ranked queue of at least 10 candidates when there are
   that many, best first, so a refusal always reveals the next. Keep the learning rules (including the place
   reserved for new listings) and never show hidden, blocked or refused listings.
2. **Swipe either way refuses.** The card follows the finger with a slight tilt, a "Not interested" mark fades in
   with the drag, and the card behind grows into the front position in step with the drag. Past a distance
   threshold, or on a fast fling, the card flies off that side; otherwise it springs back. Vertical page
   scrolling must still work when the drag starts on the card, and a tap still opens the listing. Dragging with a
   mouse works on web. Photo or heart gestures must not trigger a refusal.
3. **Learning.** A refusal uses the existing "Not interested" store and learning signal. Only the front card
   counts as shown for the skip rule.
4. **Undo and redo** are two round buttons that belong to the block (for example in a control row under the
   deck, with a "Not interested" button between them and a small position counter). Undo brings the last refused
   card back, flying in from the side it left, and takes back its effect on the weights. Redo sends it away
   again, the same side, and reapplies the effect. Several steps in both directions; a new refusal clears the
   redo steps. Disabled when there is nothing to do. The history lasts while the app runs and is cleared with the
   account. No toast or snackbar for refusing, undoing or redoing.
5. **End of the deck.** A friendly empty card when all are refused, with Undo and the existing "Show them again".
6. **Motion** is smooth and modern (spring-like return, 150 to 300 ms, buttons that react to presses, gentle
   entrance). With reduced motion the same actions happen without movement. Haptic feedback on crossing the
   threshold on phones.
7. **Access.** Everything works without swiping: the buttons, screen-reader actions, 48 px targets, labels, and
   keyboard use on web. No overflow at 360 px wide or 200% text size, English and Arabic, light and dark. On wide
   screens the deck keeps a card-like width.
8. **Loading** shows a skeleton in the deck's shape.

No new package. New strings in English and Arabic.

## Done when

Widget tests cover: a swipe each way, spring back below the threshold, a fling, several undo and redo steps, redo
cleared by a new refusal, weights changed and restored exactly, vertical scroll from the card, tap to open, the
buttons, the empty deck, reduced motion, right to left, large text at 360 px, and account change clearing the
history. Existing tests that describe the old layout are updated, with the reason in the report.
