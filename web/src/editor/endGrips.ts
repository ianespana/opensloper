// The grips just inside the ends of a selected line or curve, as
// Sloper.Editor.EndGrips: the engine gives the line each lies on
// (editor_handles), and its place follows the zoom.
import { idField, numbersField, recordsField, stringField, type JsonRecord } from '../engine/replies.ts';
import type { Vec2 } from './view.ts';

// As GRIP_GAP and MIN_GRIP_GAPS
export const GRIP_GAP = 16;
const MIN_GRIP_GAPS = 4;
// As POINT_HIT_RADIUS on the desktop, in pixels
export const GRIP_HIT_RADIUS = 7;

// Which end of which edge
export interface EndRef {
  edge: string;
  end: 'start' | 'end';
}

// The edge from that end inwards, in mm
export interface EdgeEnd extends EndRef {
  line: readonly Vec2[];
}

export interface EndGrip extends EndRef {
  at: Vec2;
}

export function parsePoints(flat: readonly number[]): Vec2[] {
  const points: Vec2[] = [];
  for (let index = 0; index + 1 < flat.length; index += 2) {
    points.push({ x: flat[index] ?? 0, y: flat[index + 1] ?? 0 });
  }
  return points;
}

export function parseEnds(result: JsonRecord): EdgeEnd[] {
  return recordsField(result, 'ends').flatMap((record): EdgeEnd[] => {
    const edge = idField(record, 'edge');
    const end = stringField(record, 'end');
    const line = parsePoints(numbersField(record, 'line') ?? []);
    return edge === undefined || (end !== 'start' && end !== 'end') || line.length < 2 ? [] : [{ edge, end, line }];
  });
}

function distance(first: Vec2, second: Vec2): number {
  return Math.hypot(second.x - first.x, second.y - first.y);
}

// The grips, gap mm in from their ends; none on an edge too short for them
export function endGrips(ends: readonly EdgeEnd[], gap: number): EndGrip[] {
  return ends.flatMap(({ edge, end, line }): EndGrip[] => {
    let length = 0;
    let at: Vec2 | undefined;
    for (let index = 1; index < line.length; index += 1) {
      const first = line[index - 1];
      const second = line[index];
      if (first === undefined || second === undefined) {
        break;
      }
      const step = distance(first, second);
      if (at === undefined && length + step >= gap && step > 0) {
        const part = (gap - length) / step;
        at = { x: first.x + (second.x - first.x) * part, y: first.y + (second.y - first.y) * part };
      }
      length += step;
    }
    return at === undefined || length < MIN_GRIP_GAPS * gap ? [] : [{ edge, end, at }];
  });
}

// The nearest grip within radius mm of at, unless at is nearer the end itself
export function gripAt(ends: readonly EdgeEnd[], at: Vec2, radius: number, gap: number): EndGrip | undefined {
  let best = radius;
  let found: EndGrip | undefined;
  for (const grip of endGrips(ends, gap)) {
    const endAt = ends.find((each) => each.edge === grip.edge && each.end === grip.end)?.line[0];
    const away = distance(grip.at, at);
    if (away <= best && (endAt === undefined || distance(endAt, at) >= away)) {
      best = away;
      found = grip;
    }
  }
  return found;
}
