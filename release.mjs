// Releases PCB Simulation, pcb-sim and its engines, to a GitHub release of this repository. A
// release holds one archive per platform, built and smoke-tested by .github/workflows/release.yml,
// and manifest.json. Every upstream version is pinned in engines/*.sh, deps/*.sh, and
// pcb-sim/Cargo.lock, so any change to the build files bumps the minor version.
// Usage: bun release.mjs plan, which prints version=<next version> unless the latest release is
// current, then bun release.mjs publish <version> <directory with the archives>.
// Needs bun, gh, and git.
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPOSITORY =
	process.env.GITHUB_REPOSITORY ?? 'spikonado/sprocket-pcb-simulation-integration';
const INITIAL_VERSION = '0.1.0';
const TAG_PREFIX = 'v';
const PLATFORMS = ['linux-x64', 'linux-arm64', 'darwin-arm64'];

const BUILD_FILES = [
	'build.sh',
	'lib.sh',
	'engines',
	'deps',
	'patches',
	'pcb-sim',
	'smoke',
	'smoke-test.py',
	'release.mjs',
	'.github/workflows/release.yml'
];

const toolDir = dirname(fileURLToPath(import.meta.url));

function run(command, args, options = {}) {
	return execFileSync(command, args, {
		encoding: 'utf8',
		stdio: ['ignore', 'pipe', 'inherit'],
		cwd: toolDir,
		...options
	});
}

function pins(directory) {
	return readdirSync(join(toolDir, directory))
		.filter((file) => file.endsWith('.sh'))
		.sort()
		.map((file) => {
			const script = readFileSync(join(toolDir, directory, file), 'utf8');
			const pin = (key) => script.match(new RegExp(`^${key}=(.+)$`, 'm'))[1];

			return { name: pin('NAME'), version: pin('VERSION'), url: pin('URL') };
		});
}

function latestRelease() {
	try {
		return JSON.parse(run('gh', ['api', `repos/${REPOSITORY}/releases/latest`], { stdio: 'pipe' }));
	} catch (error) {
		if (error.stdout?.includes('"status":"404"')) {
			return undefined;
		}

		throw error;
	}
}

async function latestManifest(release) {
	const asset = release?.assets?.find((candidate) => candidate.name === 'manifest.json');

	if (!asset) {
		return undefined;
	}

	const response = await fetch(asset.browser_download_url, {
		headers: { 'User-Agent': 'sprocket-pcb-simulation-integration' }
	});

	if (!response.ok) {
		throw new Error(`Downloading ${release.tag_name} manifest.json failed: ${response.status}`);
	}

	return response.json();
}

function lastCommit(paths) {
	return run('git', ['log', '-1', '--format=%H', '--', ...paths]).trim();
}

function changedSince(commit, paths) {
	return run('git', ['diff', '--name-only', commit, 'HEAD', '--', ...paths]).trim() !== '';
}

function nextMinor(version) {
	const [major, minor] = version.split('.').map(Number);

	return `${major}.${minor + 1}.0`;
}

function assetName(version, platform) {
	return `pcb-simulation-${version}-${platform}.tar.gz`;
}

function releaseNotes(engines, libraries, buildCommit) {
	const list = (pins) => pins.map((pin) => `- ${pin.name} ${pin.version}: ${pin.url}`);

	return [
		`\`pcb-sim\` with relocatable, headless builds of ${engines.map((pin) => `${pin.name} ${pin.version}`).join(' and ')} for ${PLATFORMS.join(', ')}, from these upstream sources:`,
		'',
		...list(engines),
		'',
		'Statically linked into them:',
		'',
		...list(libraries),
		'',
		'ngspice is patched with `patches/ngspice-*.patch` at the commit linked below so it loads its code models from `SPICE_LIB_DIR`. Each archive holds the licenses in `LICENSES/` and the sources with their SHA-256 hashes in `SOURCES.md`.',
		'',
		`Built by https://github.com/${REPOSITORY}/tree/${buildCommit}.`,
		'',
		'Written by Claude Opus 5.5 (claude-opus-5-5) through Sprocket.'
	].join('\n');
}

async function plan() {
	const previous = await latestManifest(latestRelease());

	if (!previous) {
		return INITIAL_VERSION;
	}

	if (!changedSince(previous.buildCommit, BUILD_FILES)) {
		console.error(`PCB Simulation v${previous.version} is current.`);

		return undefined;
	}

	return nextMinor(previous.version);
}

function publish(version, directory) {
	const engines = pins('engines');
	const buildCommit = lastCommit(BUILD_FILES);
	const archives = Object.fromEntries(
		PLATFORMS.map((platform) => [platform, assetName(version, platform)])
	);

	for (const archive of Object.values(archives)) {
		if (!existsSync(join(directory, archive))) {
			throw new Error(`${archive} is missing from ${directory}`);
		}
	}

	const manifest = join(directory, 'manifest.json');
	writeFileSync(
		manifest,
		`${JSON.stringify(
			{
				version,
				buildCommit,
				...Object.fromEntries(engines.map((pin) => [pin.name, { version: pin.version }])),
				platforms: archives
			},
			null,
			'\t'
		)}\n`
	);

	const tag = `${TAG_PREFIX}${version}`;

	// gh uploads the assets to a draft and publishes it only once all are in.
	run(
		'gh',
		[
			'release',
			'create',
			tag,
			'--repo',
			REPOSITORY,
			'--target',
			run('git', ['rev-parse', 'HEAD']).trim(),
			'--latest',
			'--title',
			tag,
			'--notes',
			releaseNotes(engines, pins('deps'), buildCommit),
			...Object.values(archives).map((archive) => join(directory, archive)),
			manifest
		],
		{ stdio: ['ignore', 'inherit', 'inherit'] }
	);
	console.log(`Published PCB Simulation ${tag}.`);
}

const [command, ...args] = process.argv.slice(2);

if (command === 'plan') {
	const version = await plan();

	if (version) {
		console.log(`version=${version}`);
	}
} else if (command === 'publish') {
	publish(...args);
} else {
	throw new Error('Usage: bun release.mjs plan | publish <version> <directory>');
}
