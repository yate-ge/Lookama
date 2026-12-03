import { build } from 'esbuild';
import { writeFile } from 'node:fs/promises';

const result = await build({
  stdin: { loader: 'ts', resolveDir: process.cwd(), contents: `
    import { SHAPES } from './ThirdParty/Bloub/src/bot/skins';
    import { POUR_TESTS } from './ThirdParty/Bloub/src/bot/eyefit';
    import { closedPath, toPoints } from './ThirdParty/Bloub/src/bot/shape';
    const table = POUR_TESTS.batir();
    const decalageDesYeux = (radii, state, expression) => {
      const byShape = table.get(radii);
      return byShape?.get(state + '|' + (expression ?? '')) ?? byShape?.get(state + '|') ?? { x: 0, y: 0 };
    };
    export const radii = Object.fromEntries(SHAPES.map(s => [s.id, s.radii]));
    export const offsets = Object.fromEntries(SHAPES.map(shape =>
      [shape.id, decalageDesYeux(shape.radii, 'idle', 'neutre')]));
    export const paths = Object.fromEntries(SHAPES.map(shape => [shape.id,
      closedPath(toPoints({radii:shape.radii, cx:0.13, cy:-0.27, sx:1.13, sy:0.84, rot:0.37}, 100))
        .match(/-?\\d+(?:\\.\\d+)?(?:e[+-]?\\d+)?/gi)!.map(Number)]));
  ` }, bundle: true, platform: 'node', format: 'esm', write: false
});
const data = await import(`data:text/javascript;base64,${Buffer.from(result.outputFiles[0].text).toString('base64')}`);
const number = value => Object.is(value, -0) ? '0' : String(value);
const entries = [
  ...Object.entries(data.offsets).sort(([a], [b]) => a.localeCompare(b)).map(([key, point]) =>
    `        ${JSON.stringify(key)}: CGPoint(x: ${number(point.x)}, y: ${number(point.y)}),`),
  '        "caca": CGPoint(x: 0, y: 0.17)'
].join('\n');
await writeFile('Sources/WatchU/NativeBloubEyeFit.swift', `import CoreGraphics

enum NativeBloubEyeFit {
    static func offset(shape: String) -> CGPoint {
        offsets[shape] ?? .zero
    }

    private static let offsets: [String: CGPoint] = [
${entries}
    ]
}
`);
const dictionary = object => Object.entries(object).map(([key, values]) =>
  `        ${JSON.stringify(key)}: [${values.map(number).join(', ')}]`
).join(',\n');
await writeFile('Tests/WatchUTests/NativeBloubGeometryReference.swift', `enum NativeBloubGeometryReference {
    static let radii: [String: [Double]] = [
${dictionary(data.radii)}
    ]
    static let bodyCoordinates: [String: [Double]] = [
${dictionary(data.paths)}
    ]
}
`);
console.log(`Exported ${Object.keys(data.offsets).length} resting eye-fit offsets and reference geometry for ${Object.keys(data.radii).length} shapes.`);
