"""Works out how the monitor's P39 phosphor fades, for the shader in site/js/shaders.js.

Needs: pip install numpy scipy

The model, from published physics:
  - the light centre fades exponentially, to a tenth in 20 ms, as in the P1 phosphor
  - traps keep feeding it, by bimolecular recombination: 1 / t0 / (1 + t / t0)^2 with t0 = 26.9 ms

It is fitted with four exponentials, because a shader can keep one in each colour channel.
"""

import numpy as np
from scipy.optimize import least_squares

LIGHT_CENTRE = 20 / np.log(10)
TRAPS = 26.9
STEP = 0.05

time = np.arange(0, 12000, STEP)
release = 1 / TRAPS / (1 + time / TRAPS) ** 2
centre = np.exp(-time / LIGHT_CENTRE) / LIGHT_CENTRE

# a single flash: the two one after the other
size = 1 << int(np.ceil(np.log2(2 * len(time))))
flash = np.fft.irfft(np.fft.rfft(release, size) * np.fft.rfft(centre, size), size)[: len(time)] * STEP
peak = flash.argmax()
tenth = time[peak + np.argmax(flash[peak:] < flash[peak] / 10)]
print(f'single flash: brightest after {time[peak]:.1f} ms, a tenth after {tenth:.0f} ms')

# a spot that has been lit for long, and then goes dark
left = 1 - np.cumsum(flash) * STEP
print(f'after being lit for long: a tenth after {time[np.argmax(left < 0.1)]:.0f} ms')

x = np.unique(np.concatenate([np.linspace(0, 60, 60), np.geomspace(60, 2500, 160)]))
y = np.interp(x, time, left)


def unpack(parameters):
    """Three free weights and four times. The weights add up to 1, so that a lit spot settles at full brightness."""
    return np.r_[1 - parameters[:3].sum(), parameters[:3]], np.exp(parameters[3:])


def curve(at, weights, times):
    return (weights[:, None] * np.exp(-at / times[:, None])).sum(0)


def error(parameters):
    return (curve(x, *unpack(parameters)) - y) / np.sqrt(y + 0.02)


low = np.r_[[-5] * 3, np.log([4] * 4)]
high = np.r_[[5] * 3, np.log([4000] * 4)]
starts = [(9, 40, 200, 1500), (12, 60, 250, 1500), (8, 30, 120, 900), (10, 35, 150, 2500)]
fits = [least_squares(error, np.r_[0.4, 0.2, 0.1, np.log(start)], bounds=(low, high)) for start in starts]
weights, times = unpack(min(fits, key=lambda fit: fit.cost).x)
order = times.argsort()
weights, times = weights[order], times[order]

print('weights', weights.round(5).tolist())
print('milliseconds', times.round(2).tolist())
print(f'largest error {abs(curve(x, weights, times) - y).max():.4f}')
