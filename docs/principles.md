# Engineering principles

1. **One simulation.** Editor preview and player run the same rules without graphics. Same start, actions and seed give the same result.
2. **Packs are data.** Each pack is self-contained and editable. Nothing depends on another installed pack.
3. **One definition, three uses.** Validation, editor choices and execution read the same rule definitions.
4. **Grow by data.** Add an engine primitive only when existing rules, conditions and effects cannot express the behaviour.
5. **Fail without loss.** A rejected load or import leaves the previous state intact.
6. **Keep choices reversible.** Separate simulation, presentation, storage and authored content.
7. **Native first.** One setup command and the same commands on Windows and Linux. Routine commit checks target under ten seconds.
8. **Prove it by use.** A builder feature is finished when an authored pack uses it in play.
9. **Keep process small.** One main branch, short-lived branches, human approval, GitHub Issues. Add machinery only for a demonstrated problem.
10. **Looks are replaceable.** Rules refer to names, and skins supply the images. Changing a skin never changes an outcome.
11. **One home per subject.** Correct documents in place. Cite the legacy source and reason when departing from it.
