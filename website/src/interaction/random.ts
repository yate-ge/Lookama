export class GazeRandom {
  constructor(private state: bigint) {}
  next() {
    this.state = BigInt.asUintN(64, this.state + 0x9e3779b97f4a7c15n)
    let z = this.state
    z = BigInt.asUintN(64, (z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n)
    z = BigInt.asUintN(64, (z ^ (z >> 27n)) * 0x94d049bb133111ebn)
    return z ^ (z >> 31n)
  }
  unit() {
    return Number(this.next() >> 11n) / 2 ** 53
  }
  uniform(low: number, high: number) {
    return low + (high - low) * this.unit()
  }
}
