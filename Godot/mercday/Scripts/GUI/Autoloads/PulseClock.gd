extends GlowClock

#One tick behind every glow in the GUI outside an upgrade tree: no screen runs its own looping tween. A whole-item
#glow (a complete category icon, a met requirement module, a maxed tier icon) sets its brightness through glow_of; a
#left to right sweep (the chunks of a maxed tier bar) sets chunk i through sweep_of. One-shot effects (a reject
#shake, a tier up or down flash) stay one-off tweens.
