import { cloudSymbolSeat } from './cloud-symbol'
import { drawSymbol } from '../engine/symbols'
import { accessoryContours } from '../engine/accessories'
import { contacts, type MovingHead } from './home-contact'
import { contour } from '../engine/geometry'
import { apply } from '../engine/math'
import { bust, paintBust } from '../engine/bust'
import { covered, blendEye, drawEye, type Eye } from '../engine/eyes'
import { paintSprite } from '../engine/face'
import {
  between,
  clamp,
  color,
  compose,
  matrix,
  mix,
  phase,
  pt,
  rad,
  tau,
  toward,
  type Point
} from '../engine/math'
import { relaxed, type Expression } from '../engine/motion'
import { sprite } from '../engine/sprite'
import { moodWeight, preview } from '../engine/expression'
import { PairLook } from '../engine/pair-look'
import { twoEyes } from '../engine/two-eyes'
import { eyesSymbol, bustSymbol, headSymbol, spriteHead } from './effects'
import { Cast } from './input'
import { travel, visible, type Layout } from './layout'
import { DONUT, PUPIL, pairGlow } from './donut'
import { sprites } from './roster'
export function cloudHandoff(l: Layout, e: Expression = relaxed()) {
  const origin = sprite(
    sprites[0],
    travel(l, 0, 1).frame,
    pt(),
    8.2,
    relaxed()
  ).eyes
  const end = twoEyes(l.pair, pt(), 8.2, relaxed(), pt(), PUPIL)
  return origin.map((eye, i) => {
    const mid = blendEye(eye, end[i], 0.5)
    mid.frame.x = mix(eye.frame.x, end[i].frame.x, 0.7)
    mid.frame.y = mix(eye.frame.y, end[i].frame.y, 0.7)
    mid.pupilX = mid.pupilY = 0
    return covered(mid, e, i ? 1 : -1)
  })
}
export function landing(
  l: Layout,
  p: number,
  gaze: Point,
  time: number,
  e: Expression,
  headGaze = gaze
) {
  const u = phase(p, 2.34, 2.66),
    look = phase(p, 2.78, 3)
  const layout = {
    ...l.doll,
    x: l.doll.x + 46 * l.doll.a * (1 - phase(p, 2.5, 2.65)),
    y: l.doll.y + (1 - u) * Math.max(l.h * 0.64, l.h - l.doll.y + 12 * l.scale)
  }
  const closed = (1 - phase(p, 2.78, 2.96)) * (1 - moodWeight(e, 'squint'))
  const f = bust(
    layout,
    pt(gaze.x * look, gaze.y * look),
    time,
    e,
    pt(headGaze.x * look, headGaze.y * look)
  )
  const eyes = f.eyes.map((eye) => ({
    ...eye,
    lid: mix(eye.lid, 0.7, closed),
    curve: mix(eye.curve, 0.2, closed),
    soft: mix(eye.soft, 0.2, closed),
    pupilX: eye.pupilX * (1 - closed),
    pupilY: eye.pupilY * (1 - closed)
  }))
  return { layout, f, eyes }
}
export function fallingEyes(
  l: Layout,
  p: number,
  pair: Eye[],
  doll: Eye[],
  joy = 0
) {
  const closing = phase(p, 2, 2.25) * (1 - joy),
    travel = phase(p, 2.13, 2.5)
  return pair.map((e, i) => {
    const closed = {
      ...e,
      lid: mix(e.lid, 0.7, closing),
      curve: mix(e.curve, 0.2, closing),
      soft: mix(e.soft, 0.2, closing),
      pupilX: e.pupilX * (1 - phase(p, 2, 2.12)),
      pupilY: e.pupilY * (1 - phase(p, 2, 2.12))
    }
    const landed = blendEye(closed, doll[i], travel)
    landed.frame.y += Math.sin(travel * Math.PI) * l.h * 0.019
    return landed
  })
}
export class Scene {
  titleMoving = false
  private fresh = true
  private heads: MovingHead[] = []
  private pairLook = new PairLook()
  private offsets = Array.from({ length: 13 }, () => pt())
  constructor(
    private ctx: CanvasRenderingContext2D,
    readonly cast: Cast
  ) {}
  draw(l: Layout, p: number, time: number, dt: number, still: boolean) {
    const ctx = this.ctx,
      cast = this.cast
    if (this.fresh && p === 0 && !cast.pointer) cast.seedHome(l)
    this.fresh = false
    this.heads.length = 0
    if (p < 1) {
      const cloud = travel(l, 0, p)
      for (let i = 1; i < sprites.length; i++) {
        const pose = travel(l, i, p)
        if (
          !visible(l, pose, pose.d) ||
          (p > 0.04 &&
            Math.hypot(pose.x - cloud.x, pose.y - cloud.y) + pose.d * 0.85 <
              cloud.d * 0.32)
        )
          continue
        const target = toward(pt(l.w * 0.78, l.h * 0.37), pose, l.scale)
        const gaze = cast.aim(i, pose, l, time, dt, target)
        const head = cast.head(i, gaze, dt),
          scatter = phase(p, 0, 0.22)
        const watch = toward(cloud, pose, l.scale)
        const e = cast.expression(i, time, still)
        const watchCloud = cast.isAttending(i, time) ? 0 : scatter
        if (watchCloud > 0.001 && e.mood === 'relaxed') {
          e.mood = e.visual = 'wide'
          e.strength = scatter
          e.age = p * 1.6
        }
        this.spriteAt(
          l,
          i,
          pose,
          p,
          time,
          e,
          between(gaze, watch, watchCloud),
          between(head, watch, watchCloud),
          still,
          dt
        )
      }
    }
    if (p < 1.5) {
      const pose = travel(l, 0, p),
        e = cast.expression(0, time, still)
      const gaze = cast.aim(
        0,
        pose,
        l,
        time,
        dt,
        pt(mix(-0.5, -0.6, l.land), -0.55)
      )
      const head = cast.head(0, gaze, dt),
        zoom = phase(p, 1, 1.5)
      const f = this.spriteAt(
        l,
        0,
        pose,
        p,
        time,
        e,
        between(gaze, pt(), zoom),
        between(head, pt(), zoom),
        still,
        dt
      )
      if (this.heads.length)
        contacts(
          l,
          this.heads,
          (1 - phase(p, 0, 0.13)) * l.contactStrength,
          this.titleMoving
        )
      if (p > 1) {
        const handoff = cloudHandoff(l, cast.expression(13, time, still)),
          u = phase(p, 1, 1.5)
        const origin = sprite(
          sprites[0],
          travel(l, 0, 1).frame,
          gaze,
          time,
          e,
          head
        ).eyes
        const shown = origin.map((e, i) => blendEye(e, handoff[i], u))
        shown.forEach((eye) => drawEye(ctx, eye, '#21113F'))
        return shown
      }
      return f.eyes
    }
    const pairMood = cast.expression(13, time, still)
    let pair: Eye[] = []
    if (p < 2.78) {
      const look = cast.aim(
        13,
        l.pair,
        l,
        time,
        dt,
        pt()
      )
      const pairGaze = this.pairLook.update(
        look,
        pairMood.mood,
        time,
        still,
        1 + 3.5 * (pairMood.drowsiness ?? 0)
      )
      pairMood.blink = Math.max(pairMood.blink, pairGaze.blink)
      pair = twoEyes(
        l.pair,
        pairGaze.look,
        time,
        pairMood,
        pairGaze.head,
        PUPIL
      )
      const left = pair[0].frame,
        right = pair[1].frame
      const shift =
        Math.max(0, 4 - left.x + Math.hypot(left.a, left.c)) -
        Math.max(0, right.x + Math.hypot(right.a, right.c) - l.w + 4)
      pair.forEach((e) => (e.frame.x += shift))
    }
    pairGlow(ctx, l, phase(p, 1.8, 2) * (1 - phase(p, 2, 2.2)))
    let shown: Eye[], ink: string, clip: Path2D | undefined
    const entry = phase(p, 1.5, 1.95)
    if (p < 2) {
      const start = cloudHandoff(l, pairMood)
      const opening = phase(p, 1.54, 1.76)
      shown = start.map((e, i) => ({
        ...blendEye(e, pair[i], entry),
        pupilX: pair[i].pupilX * opening,
        pupilY: pair[i].pupilY * opening
      }))
      ink = color('#21113F', DONUT, phase(p, 1.74, 2))
    } else if (p <= 2.13) {
      shown = pair.map((eye) => {
        const t = phase(p, 2, 2.25) * (1 - moodWeight(pairMood, 'squint'))
        return {
          ...eye,
          clipped: t > 0 ? undefined : eye.clipped,
          lid: mix(eye.lid, 0.7, t),
          curve: mix(eye.curve, 0.2, t),
          soft: mix(eye.soft, 0.2, t),
          pupilX: eye.pupilX * (1 - phase(p, 2, 2.12)),
          pupilY: eye.pupilY * (1 - phase(p, 2, 2.12))
        }
      })
      ink = color(DONUT, '#FFC933', phase(p, 2.14, 2.47))
    } else {
      const e = cast.expression(14, time, still)
      const head = pt(l.doll.x, l.doll.y + 75 * l.doll.a)
      const look = cast.aim(
        14,
        head,
        l,
        time,
        dt,
        pt(mix(0.4, 0.8, l.land), mix(-0.6, -0.1, l.land))
      )
      const doll = landing(l, p, look, time, e, cast.head(14, look, dt))
      if (p >= 2.3) {
        paintBust(ctx, doll.f)
        cast.hits.push({ id: 14, path: doll.f.body, center: head })
      }
      const target = doll.eyes.map((eye) => ({
        ...eye,
        clipped: undefined,
        frame: {
          ...eye.frame,
          x: eye.frame.x - doll.layout.x + l.doll.x,
          y: eye.frame.y - doll.layout.y + l.doll.y
        }
      }))
      shown =
        p >= 2.78
          ? doll.eyes
          : fallingEyes(l, p, pair, target, moodWeight(pairMood, 'squint'))
      ink = color(
        color(DONUT, '#FFC933', phase(p, 2.14, 2.47)),
        '#FFFFFF',
        phase(p, 2.45, 2.62)
      )
      if (p >= 2.57) clip = doll.f.body
      const r = cast.symbol(14, time)
      if (r && p > 2.65) {
        ctx.save()
        ctx.globalAlpha *= r.alpha
        bustSymbol(ctx, doll.f, r.name, r.age, still, e.intensity)
        ctx.restore()
      }
    }
    const path = new Path2D()
    ctx.save()
    if (clip) ctx.clip(clip)
    for (const eye of shown)
      path.addPath(drawEye(ctx, eye, ink, p >= 2.78 ? '#1F4FD8' : undefined))
    ctx.restore()
    cast.hits.push({
      id: p < 2.65 ? 13 : 14,
      path,
      center: pt(
        (shown[0].frame.x + shown[1].frame.x) / 2,
        (shown[0].frame.y + shown[1].frame.y) / 2
      )
    })
    const reaction = cast.symbol(13, time)
    if (reaction && p < 2.65) {
      ctx.save()
      ctx.globalAlpha *= reaction.alpha
      eyesSymbol(
        ctx,
        shown,
        reaction.name,
        reaction.age,
        l.w,
        l.h,
        still,
        pairMood.intensity,
        {
          x: l.titles[2].x,
          y: l.titles[2].y,
          w: l.titles[2].width,
          h: l.titles[2].width * 0.19
        },
        DONUT
      )
      ctx.restore()
    }
    return shown
  }
  private spriteAt(
    l: Layout,
    id: number,
    pose: ReturnType<typeof travel>,
    p: number,
    time: number,
    e: Expression,
    gaze: Point,
    headGaze: Point,
    still: boolean,
    dt: number
  ) {
    const cast = this.cast,
      ctx = this.ctx
    const float = (1 - phase(p, 0, 0.8)) * (still ? 0 : 1),
      cycle = (time * tau) / (4 + ((id * 1.31) % 3)) + id * 2.53
    let x = pose.x + Math.sin(cycle) * 6 * l.scale * float,
      y = pose.y + Math.cos(cycle * 0.94) * (4 + (id % 6)) * l.scale * float
    let away = pt()
    const pointer = cast.pointerFor(id)
    if (pointer && float) {
      const dx = x - pointer.x,
        dy = y - pointer.y,
        n = Math.hypot(dx, dy)
      const push =
        ((1 - clamp(n / (pose.d * 1.1))) * 14 * l.scale * float) /
        Math.max(n, 1)
      away = pt(dx * push, dy * push)
    }
    this.offsets[id] = between(this.offsets[id], away, -Math.expm1(-dt / 0.09))
    x += this.offsets[id].x * float
    y += this.offsets[id].y * float
    const kick = cast.kick(id, time)
    x += kick.x * l.scale * float
    y += kick.y * l.scale * float
    const rotation = (Math.sin(cycle * 0.82) * 3 * rad + kick.turn) * float,
      k = pose.frame.a
    const m = compose(
      matrix(x, y, k),
      matrix(
        0,
        0,
        Math.cos(rotation),
        Math.sin(rotation),
        -Math.sin(rotation),
        Math.cos(rotation)
      )
    )
    const f = sprite(
      sprites[id],
      m,
      gaze,
      still ? 8.2 : time + id * 0.37,
      e,
      headGaze
    )
    let silhouette = f.body
    if (p < 0.5 && sprites[id].accessory) {
      silhouette = new Path2D(f.body)
      for (const loop of accessoryContours(sprites[id].accessory, f)) {
        f.extras.push(loop)
        const rim = loop.map((v) => apply(f.layout, v.x, v.y))
        silhouette.moveTo(rim[0].x, rim[0].y)
        for (let i = 1; i < rim.length; i++)
          silhouette.lineTo(rim[i].x, rim[i].y)
        silhouette.closePath()
      }
    }
    const paint = (shift: Point) => {
      ctx.save()
      ctx.translate(shift.x, shift.y)
      ctx.globalAlpha *= l.opacity?.[id] ?? 1
      let hitPath = silhouette
      if (shift.x || shift.y) {
        hitPath = new Path2D()
        hitPath.addPath(silhouette, {
          a: 1,
          b: 0,
          c: 0,
          d: 1,
          e: shift.x,
          f: shift.y
        })
      }
      if (p < 1.48)
        paintSprite(
          ctx,
          sprites[id],
          f,
          e,
          id === 0 ? 1 - phase(p, 0.12, 0.94) : 1,
          p <= 1
        )
      const center = pt(x + shift.x, y + shift.y)
      let loops: Point[][] | undefined
      const outline = () =>
        (loops ??= [
          contour(sprites[id].shape).points.map((v) =>
            apply(f.bodyFrame, v.x, v.y)
          ),
          ...f.extras.map((loop) => loop.map((v) => apply(f.layout, v.x, v.y)))
        ].map((loop) => loop.map((v) => pt(v.x + shift.x, v.y + shift.y))))
      if (p < 0.5 && cast.marbles.balls.length)
        cast.colliders.push({
          id,
          center,
          radius: pose.d * 1.25,
          loops: outline()
        })
      cast.hits.push({ id, path: hitPath, center, outline })
      const reaction = cast.symbol(id, time)
      if (reaction) {
        const large = id === 0 && p > 0.7
        const box = spriteHead(sprites[id], f)
        ctx.save()
        ctx.globalAlpha *= reaction.alpha
        const level = e.intensity ?? preview[e.mood].intensity
        if (large) {
          const title = l.titles[1]
          const rim = contour(sprites[id].shape).points.map((v) =>
            apply(f.bodyFrame, v.x, v.y)
          )
          const { at, k } = cloudSymbolSeat(
            reaction.name,
            box,
            rim,
            level,
            still,
            l.w,
            l.h,
            { x: title.x, y: title.y, w: title.width, h: title.width * 0.21 },
            l.scale
          )
          ctx.globalAlpha *= 1 - phase(p, 1.12, 1.43)
          drawSymbol(
            ctx,
            reaction.name,
            sprites[id].body,
            at,
            k,
            reaction.age,
            still,
            0,
            { w: l.w, h: l.h },
            level
          )
        } else {
          headSymbol(
            ctx,
            box,
            reaction.name,
            sprites[id].body,
            reaction.age,
            l.w,
            l.h,
            still,
            level
          )
        }
        ctx.restore()
      }
      ctx.restore()
    }
    if (p < 0.13) this.heads.push({ id, at: pt(x, y), frame: f, paint })
    else paint(pt())
    return f
  }
}
