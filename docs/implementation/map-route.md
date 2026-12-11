# F12. A line from the university to the chosen room on the map

Read [README.md](README.md) and the "For every card" section of [finish.md](finish.md) first. Earlier work is in
the tree, uncommitted. Keep it.

## The owner's request

On the map, selecting a room draws a line from the university to that room, as an animation, and tells the
estimated time and distance.

## What to build

1. In the student map screen, selecting a listing draws a line from the university to its pin. The line animates
   from the university outwards (about 600 to 900 ms, eased), ending with a small pulse at the room. Choosing
   another room replaces it smoothly; closing the selection removes it. Both ends are clearly marked.
2. The university is the one chosen on Home, Search, Map and Filters; with "All universities", the student's own,
   or the listing's own campus when the student has none. Changing it redraws the line.
3. An info card by the line (and in the existing selected-listing preview): university name, distance, and the
   estimated walking time from the shared helpers (`shownWalkingMinutes`: no walking time beyond 60 minutes; say
   it is too far to walk). The numbers count up as the line draws. They must equal what cards and the listing page
   show for the same pair.
4. It is a straight line with an estimate, not a street route: no routing service or new outside call. Label it
   "about", and say in the card that it is a direct line.
5. The camera moves smoothly so that both ends and the line are visible above the preview card, without fighting a
   user who is panning or zooming.
6. The same line on the listing page's map ("Location on Map" and the full map opened from it).
7. A listing without a pin shows no line and says why nothing is drawn. Reduced motion: the line and numbers
   appear at once. Screen readers hear the information. Arabic and English, light and dark, 360 px and 200% text.
   No new package.

Done when tests cover the drawing and its removal, switching rooms and universities, the far and no-pin cases,
reduced motion, and that the numbers match the shared helpers.
