---
description: "Shape a parametric pattern with curves through points, offset edges, rounded corners, mirrored or moved copies and repeats."
---

# Curves, copies and repeats

Beyond points, lines and simple curves, a few operations shape a pattern
further: curves through several points, edges that follow other edges at a
distance, rounded corners, copies that are turned, mirrored or moved, and rows
of evenly spaced points. Each stays parametric, so it follows the measurements
like everything else.

## Curve paths

A curve path is one smooth curve through several points, for armholes,
necklines and crotch curves. At each point it has one direction of travel, so
the curve has no kink where it passes through. Each point also has a handle
reaching back (**handle in**) and one reaching on (**handle out**); the first
point has only a handle out and the last only a handle in.

Select a curve path to see its handles. Drag a handle's end to change the
point's direction and that handle's length, or type them in its properties:
**Point 2 angle**, **Point 2 handle in**, **Point 2 handle out** and so on,
with **Point 2 angle in** at a [corner](#corners),
numbered from the start. Like any field they take formulas, such as
`Back_shoulder.angle - 90` to leave the shoulder square, and once one is a
formula its handle is changed only in the properties, or by dragging with
++ctrl++ held ([Keeping a formula](drawing.md#keeping-a-formula)). In formulas elsewhere the
same values are `node2.angle`, `node2.lengthIn` and `node2.lengthOut`, after the
path's name: `Armhole.node2.angle`.

To draw one, use the Curve tool (++c++): click the start and the second point
as for a curve, then hold ++shift++ and click each further point. Each
Shift+click carries the curve on through the point, so the curve becomes one
curve path; a plain click starts a separate curve from the end instead, and
++escape++ stops. The point the path ended at turns to run smoothly on to the
new one, and the handles you had already set stay. Each Shift+click is its own
undo step. A curve that something already uses, such as a piece, cannot be
carried on, because its end would move.

### Adding and removing points

A curve or curve path can be given another point, or lose one. It keeps its
name, its role and everything that uses it. A curve becomes a curve path.

| To | Do |
| --- | --- |
| Add a point on the curve | Select the curve alone, then double-click it where the point goes. The curve keeps its shape |
| Run it through a point you have | Select the curve and the point, then Tools → Edge → Insert Node. The curve bends to the point |
| Take a point out | Select the curve path and the point, then Tools → Edge → Remove Node |

- A point added on the curve is offset across and down from the curve's point
  before it.
- A handle set by a formula keeps it, multiplied: `(@neck / 6) * 0.42`.
- A point taken out stays in the draft. Its neighbours' handles grow, so taking
  out a point just added gives the same curve back.
- Formulas that read a point's values, as `node3.angle`, go on reading that
  point under its new number. A formula that read a point taken out keeps the
  value it read.
- Only a point between the ends can be taken out. Move an end by
  [its square](drawing.md#moving-an-end-to-another-point).
- A point placed from the curve cannot be added to it, as the curve would read
  itself.
- Deleting a point in the middle and choosing
  [Detach](index.md#deleting-what-is-in-use) takes it out of the curve path too.

In the web app, both commands are in the Tools box.

### Corners

A curve path can turn sharply at a point between its ends, as a collar's
point or the top of a sleeve cap meeting its underarm seam. Such a point is a
**corner**: its handle in has a direction of its own, so the two handles turn
apart.

| To | Do |
| --- | --- |
| Make a corner | Tick **Point 2 corner** in the path's properties, or select the path and the point, then Tools → Edge → Corner Node |
| Make it smooth again | Untick the box, or Tools → Edge → Smooth Node |

- A new corner looks the same as before. Its **Point 2 angle in** starts as
  its angle; drag the handle in, or type a formula, to turn it.
- The angle is the direction leaving the point, and the angle in the
  direction arriving.
- Made smooth again, the handle in turns to the angle, so the curve leaving
  the point stays as it is.
- Formulas read it as `node2.angleIn`. At a smooth point it is the angle, so
  a formula reading it goes on working either way.
- Offset edges and seam allowances meet at a corner as at the corner between
  two edges: mitred outside and cut back inside.
- Only a point between the ends can be a corner.

In the web app, both commands are in the Tools box, and the box is in the
Properties tab.

The [Automation API](../scripting/index.md) makes curve paths too, and copy
and paste copies them; the
[bodice block with curve paths](../getting-started/examples.md) example has
two.

## Offset edges

An offset edge follows an edge, or a run of edges joined end to end, at a
distance: topstitching, facings, linings and turn-backs. Select the edge or
edges and choose Tools → Offset:

| Command | Makes an edge |
| --- | --- |
| Offset Edge Left, Offset Edge Right | On that side, going along the selected run |
| Offset Inside Piece, Offset Outside Piece | Inside or outside the selected piece, along its selected edges |

The new edge starts 10 mm away (1 cm, ½ in), as construction: set its
distance in the properties and give it a role, such as a stitch line, so it is
marked on the piece. It follows its edges when they move. Outer corners are
mitred and inner ones trimmed where the offsets cross. A short edge that an
inner corner leaves no room for, such as a small step, is left out of the
offset, and the offsets either side meet where they cross. It is invalid when a curve
bends more tightly than the distance, or when its first edge is left out.

An offset can also end on another edge: cut back where it crosses it, or
carried on straight to it. A [facing's](features.md#facing) inner edge ends on
the shoulder and the centre front this way, whatever the width.

## Rounded corners

Select two straight edges that meet at a point and choose Tools → Edge → Round
Corner. An arc replaces the corner, 10 mm in radius (1 cm, ½ in) to start, and
both edges are cut back where it meets them. The radius is a formula in the
arc's properties. The sharp corner stays behind as construction, as a guide.

A piece already made from the edges is rounded too, in the same step: it takes
the arc and what is left of the edges, and keeps its notches, seams, cut,
grainline and material. A notch on the part cut away moves to the end of the
arc beside it. A corner on the edge a piece is folded on cannot be rounded,
since a fold has to stay one straight edge.

Round Corner works on lines and curves that share an endpoint. If the radius
cannot make an arc tangent to both edges, reduce it in the arc's properties.
To round a second corner on the same edge, select the part that is left.

## Copies that follow: transforms

Tools → Transform makes copies of the selected points and edges that are
turned, mirrored or moved, and that follow their sources when the pattern
changes. Each leaves the sources where they are. After choosing one, you
place the copies with clicks on the canvas. A dashed ghost of the copies
follows the pointer, and the status bar gives the value a click would set:

| Command | Clicks | Used for |
| --- | --- | --- |
| Rotate Copy… | The point to turn about, then where to turn to | Moving a dart, slash and spread |
| Mirror Copy… | A straight edge, or two points on the line to reflect in | Making a half whole |
| Move Copy… | The point to move from, then where it goes | Moving a section aside to develop it: facings, yokes, pockets |

- **Rotate** turns the copies so the middle of the sources faces the pointer.
  - It snaps so a copied point lands on the line from the pivot to another
    point, as when closing a dart onto its other leg. The status bar names
    both points.
  - It also snaps so a copied straight edge lies along another straight edge.
  - Otherwise it turns in whole degrees. Hold ++shift++ for steps of 15°.
- **Move** snaps to points, edges and crossings as the drawing tools do.
  - Moving from one point onto another writes **Across** and **Down** as
    formulas, `C.x - B.x` and `C.y - B.y`, so the copies follow both points.
  - Click the point to move from a second time to put the copies beside the
    sources: **Across** is then their width and a 20 mm gap, rounded up.
- Hold ++ctrl++ to turn snapping off.
- ++escape++ gives up, changing nothing.

The transform is selected when it is made, and the view moves, zooming out if
it must, to show the sources and the copies. Its **Angle**, **Across** and
**Down** can be changed in the properties afterwards, and take formulas. A
dart's angle, for example, is the difference between its legs' angles,
`Dart_leg_2.angle - Dart_leg_1.angle`.

In the web app, the three commands are in the Tools box.

To change a transform later, drag one of its copies, a point or an edge.
The dashed ghost follows the pointer and snaps as when placing it, and
nothing changes until you let go, one undo step:

- **Rotate** turns by as much as the pointer turns about the pivot.
- **Move** shifts by as much as the pointer moves. Dropping a copied point
  onto another point writes the formulas that follow both.
- **Mirror** can be dragged only when it is in a line through a point at an
  angle. One in an edge or two points keeps to them.
- Hold ++shift++ for steps of 15°, and ++ctrl++ to turn snapping off.
  ++escape++ gives up.
- A field written as a formula is left alone: the status bar says to change
  it in the properties.

The copies are named after their sources with a suffix, such as `A_r1`.
Copied points are drawn as diamonds rather than dots. Hover over or select a
copy to see a faint dashed line to its source, which lights up; selecting the
transform shows this for all its points. Double-click a copy, or choose Tools →
Transform → Go to Source, to select its source and bring it into view; with
the transform selected, Go to Source selects everything it copies. Dragging a
copy changes its transform, as above, rather than the copy alone. Copies can
be used by any other operation, and a copied edge can be given another role. To make a
piece from copied edges, click inside them with the Piece tool. Deleting the
transform deletes its copies; a copy cannot be deleted on its own.

For example, to move a shoulder dart to the side seam: draw a line from the
bust point to the side seam and split the side seam there; select the outline
between the dart and that line, and Rotate Copy it about the bust point by the
dart's angle, so the shoulder dart closes and a side dart opens; make the
originals construction; click inside the new outline.

## Repeats

A repeat is a row of evenly spaced points between two points or along an
edge, for buttons, buttonholes, pleats, tucks and belt loops. Its **Count** is
a formula, so the row can grow with the pattern, such as
`round(Centre_front.length / 8)`, and **Ends** says whether the first and last
points sit on the ends or the row is spaced between them.

The points are named after the repeat and their number, `Btn[1]`, `Btn[2]` and
so on, and can be used like other points, in formulas as `Btn[2].x`. When the
count drops, anything that used a point that has gone shows an error instead of
moving to another point; when the count rises again, the point comes back.

Select the first point of a repeat to edit the repeat. Give it a marker, such
as Button or Buttonhole, and every point in the row gets it and is marked on
the piece. The [Features tab](features.md#buttons) makes the buttons and
buttonholes of an opening this way in one step.

To make one, select two points, or one line or curve, and choose Tools →
Points → Repeat Points. The new repeat has three points, the first and last on
the ends, and its first point is selected so you can set **Count** and **Ends**
in the Properties tab. The [Automation API](../scripting/index.md) makes them
with `add_repeat`, and copy and paste copies them.
