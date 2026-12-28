# Spring PetClinic Benchmark

Compares the performance of three web architectural patterns using the [Spring PetClinic](https://github.com/spring-projects/spring-petclinic) sample application. Each implementation runs **Create Pet** and/or **Find Owners** operations, measured end-to-end with JMeter and Selenium WebDriver inside Docker.

| Implementation | Port(s) | Pattern |
|---|---|---|
| Petclinic-Thymeleaf | 8080 | MPA — full page reloads |
| Petclinic-HtmlFlow-DataStar | 8081 | Hypermedia SSE — DOM patching via DataStar |
| Petclinic-React | 8082 (backend) / 4444 (frontend) | SPA — REST API + client-side rendering |

## Online Demo

Try the **Petclinic-HtmlFlow-DataStar** implementation online:
🔗 https://petclinic-datastar.htmlflow.org/

## Prerequisites

- Docker Compose v2+

## Quick Start

```bash
cd benchmark
./run-benchmark.sh
```

Select implementations and test types:

```bash
./run-benchmark.sh [implementation(s)]                 # Specific implementations
./run-benchmark.sh --tests [cp|fo]                     # Specific test (all implementations)
./run-benchmark.sh [implementation] --tests [cp|fo]    # Specific implementation and test
```

Run without automatic teardown (useful for debugging):

```bash
./run-benchmark.sh --manual
```

### Manual Mode

`--manual` starts only the server containers and prints instructions. It does not run JMeter, set up signal traps, or tear down containers — you control everything:

```bash
./run-benchmark.sh --manual

# Then run the benchmark manually:
docker compose up -d jmeter
docker compose logs -f jmeter

# Or enter the JMeter container interactively:
docker compose run --rm --entrypoint bash jmeter

# Stop all services when done:
docker compose down -v
```

## Benchmark

Each JMeter thread group runs `WARMUP_LOOPS` + `TEST_LOOPS` iterations. Warmup iterations are discarded. Both create-pet and find-owners use Selenium WebDriver (Chrome headless) to measure end-to-end user-perceived performance.

### Test Types

1. **Create Pet (cp)** — Opens the owner details page, fills the pet creation form, submits, and waits for the DOM to reflect the new pet.
2. **Find Owners (fo)** — Opens the search form, types a last name, submits, and waits for the results table.

### Configuration

Set `TEST_LOOPS` and `WARMUP_LOOPS` in the environment to override the local defaults. The thread count and owner ID are set in `benchmark/jmeter/run-jmeter.sh`.

| Variable | Default | Description |
|---|---|---|
| `TEST_THREADS` | 1 | Concurrent browser sessions |
| `TEST_LOOPS` | 250 | Measured iterations per thread |
| `WARMUP_LOOPS` | 25 | Warm-up iterations (discarded) |
| `OWNER_ID` | 1 | Pet owner used in the test |

#### Browser profiles

Set `JMETER_TOOLCHAIN` before building the JMeter image to choose a browser profile:

| Toolchain | Browser and ChromeDriver | Selenium |
|---|---|---|
| `chromium-156` (default) | Debian Chromium 156.0.8078.149 | 4.54.0 |
| `chrome-for-testing-159` | Chrome for Testing 159.0.8154.107 | 4.55.0 |

Both use JMeter 5.6.3, the WebDriver plugin 4.13.0.3, and Plugins Manager 2.0. Each set is pinned in its own file under `benchmark/docker/toolchains/`.

#### Dependency versions

| Environment variable | Dependency |
|---|---|
| `HTMLFLOW_DATASTAR_VERSION` | HtmlFlow Datastar Maven artifact, which brings in the matching HtmlFlow and HtmlFlow Kotlin versions |
| `DATASTAR_SDK_VERSION` | Datastar Kotlin SDK Maven artifact |
| `DATASTAR_VERSION` | Datastar JavaScript Git tag, including the `v` prefix (e.g. `v1.0.2`) |

These overrides are optional. Set the Maven versions before running `docker compose build petclinic-htmlflow-datastar` from the `benchmark` directory. The JavaScript version is applied at runtime.

## Results

Results are saved to `benchmark/results/report_YYYYMMDD_HHMMSS/`:

| File | Description |
|---|---|
| `results.jtl` | Raw JMeter sample results, including the number of HTTP(S) request starts in each timed run |
| `http-requests.tsv` | Scenario name and HTTP(S) request count for each timed run |
| `http-request-details.tsv` | One row per browser-observed request start, with scenario, measured run, application/asset category, URL, delivery, and HTTP status when available |
| `jmeter.log` | JMeter output (test + warmup) |
| `report/index.html` | JMeter HTML dashboard |
| `report/statistics.json` | Machine-readable JMeter statistics |
| `server_logs/*.log` | `docker compose logs` per service |

To print a Markdown summary with task completion time, error rates, and HTTP requests per run, use `jq` and run this from the repository root with your results directory:

```bash
bash benchmark/report.sh benchmark/results/report_YYYYMMDD_HHMMSS
```

## Docker Architecture

All services use `network_mode: "host"` — containers share the host network. The browser inside the JMeter container accesses servers via `localhost`, and the React frontend API calls reach the backend without proxy configuration.

| Container | Base Image | Build | Port |
|---|---|---|---|
| `petclinic-thymeleaf` | `eclipse-temurin:17-jre` | Gradle bootJar (JDK 17 multi-stage) | 8080 |
| `petclinic-htmlflow-datastar` | `eclipse-temurin:21-jre` | Gradle bootJar (JDK 21 multi-stage) | 8081 |
| `petclinic-react-backend` | `eclipse-temurin:17-jre` | Maven package (JDK 17 multi-stage) | 8082 |
| `petclinic-react-frontend` | `node:20-bookworm` | npm ci | 4444 |
| `jmeter` | `debian:bookworm-slim` | Pinned JMeter, WebDriver, Selenium, and Chromium toolchain | — |

### JMeter Container

To switch toolchains locally, build the selected JMeter image before running the benchmark:

```bash
cd benchmark
JMETER_TOOLCHAIN=chrome-for-testing-159 docker compose build jmeter
JMETER_TOOLCHAIN=chrome-for-testing-159 ./run-benchmark.sh
```

The JMeter container entrypoint (`entrypoint-jmeter.sh`) waits for all selected services to be reachable (via `/dev/tcp` health checks in the entrypoint itself), then delegates to `jmeter/run-jmeter.sh`. The test plan (`petclinic_benchmark.jmx`) contains separate thread groups per implementation and test type, gated by `IfController` conditions based on the `IMPLS` and `TESTS` JMeter properties.

## Project Structure

```
├── petclinic-thymeleaf/                   # Thymeleaf MPA (Kotlin, Gradle)
├── petclinic-htmlflow-datastar/           # HtmlFlow-DataStar SSE (Kotlin, Gradle)
├── petclinic-react/                       # React SPA (Java + TypeScript, Maven + npm)
├── .dockerignore
├── .gitignore
├── README.md
└── benchmark/
    ├── run-benchmark.sh                   # Entry point
    ├── docker-compose.yml                 # Service definitions
    ├── lib/
    │   └── common.sh                      # Colors, print helpers
    ├── jmeter/
    │   ├── run-jmeter.sh                  # JMeter execution wrapper
    │   └── petclinic_benchmark.jmx  # JMeter test plan
    ├── webdriver-samples/
    │   ├── create_pet/
    │   │   ├── thymeleaf_create_pet.groovy
    │   │   ├── htmlflow_datastar_create_pet.groovy
    │   │   └── react_create_pet.groovy
    │   └── find_owners/
    │       ├── thymeleaf_find_owners.groovy
    │       ├── htmlflow_datastar_find_owners.groovy
    │       └── react_find_owners.groovy
    ├── docker/
    │   ├── Dockerfiles/
    │   │   ├── Dockerfile.thymeleaf
    │   │   ├── Dockerfile.htmlflow-datastar
    │   │   ├── Dockerfile.react-backend
    │   │   ├── Dockerfile.react-frontend
    │   │   └── Dockerfile.jmeter
    │   └── entrypoint-jmeter.sh
    └── results/                           # (gitignored) Benchmark output
```
