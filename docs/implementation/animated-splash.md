# F14. Animated logo splash

Read [README.md](README.md) and the "For every card" section of [finish.md](finish.md) first. Earlier work is in
the tree, uncommitted. Keep it.

## The owner's request

An animation of the logo on the splash screen. Rebuild the logo from its elements and animate those, rather than
showing a still, solid picture.

## What to build

1. The logo as separate drawn parts (it is already drawn in code: `UniStayLogo` in the design system): the two
   shield halves, the arc, the house with its window and chimney, the cap's board and its tassel. A progress value
   builds them. The finished frame must match the current logo exactly (test it pixel for pixel or by painting
   calls).
2. A sequence of about 1.8 to 2.2 seconds with real easing and a little overshoot: for example the shield halves
   meet, the arc draws round, the house rises and its window lights, the cap drops in and settles, the tassel
   swings; then the "UniStay" name reveals and the tagline fades up. It should feel crafted and modern, not a
   stack of fades.
3. If the app is still starting when the sequence ends, a quiet loop (a gentle tassel sway or breathing glow)
   until it is ready. Never hold the app back beyond the sequence: when it is ready earlier, finish the sequence;
   when ready later, leave at once. A tap skips to the end. Leaving is a smooth transition into the first screen
   (the logo travelling to the welcome screen's logo when that is next).
4. Shown once at a cold start (and a web reload), never on ordinary navigation. It must not delay or break a push
   notification tap, an email action link, a shared listing link or the setup message.
5. Native launch screens (Android, including Android 12, iOS) and the web splash show only the matching
   background (or the mark in its starting state), so nothing static flashes before the animation. Use
   `packages/unistay_design_system/tool/generate_icons.dart` for any image; app icons stay as they are.
6. Student, landlord and admin apps, each in its own colours as the icons are. Light and dark. Reduced motion:
   the finished logo, briefly. Screen readers hear the app's name once. No new package (no Lottie or Rive).

Done when tests cover the final frame, the timing rules, skip, reduced motion, each start route in item 4, and
that it plays once. Render several frames to PNG files in the scratchpad so the owner can see them, and look at
them yourself.
