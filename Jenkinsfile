// Team Sirius - OpsFlow pipeline, LOCAL variant (paste into Jenkins: Definition = Pipeline script)
// Builds the repo shared by Vagrant at /vagrant. For trying things out only:
// uncommitted changes go into the image, but the tag uses the last commit's SHA.
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }
  parameters {
    string(name: 'GATE_SEVERITY', defaultValue: 'CRITICAL', description: 'Trivy severities that fail the build, e.g. CRITICAL or HIGH,CRITICAL')
  }
  environment {
    DOCKER_BUILDKIT = '1'
    BACKEND_IMAGE   = 'opsflow-backend'
    FRONTEND_IMAGE  = 'opsflow-frontend'
    TRIVY_IMAGE     = 'aquasec/trivy:0.76.2'   // same version as the team Jenkinsfile on main
  }

  stages {
    stage('Checkout & version') {
      steps {
        // Copy the host repo (shared at /vagrant) into the workspace, without host node_modules
        sh '''
          git config --global --add safe.directory '*'
          tar -C /vagrant --exclude=node_modules --exclude=.vagrant -cf - . | tar -xf -
        '''
        script {
          env.GIT_COMMIT  = sh(script: 'git rev-parse HEAD', returnStdout: true).trim()
          env.GIT_URL     = 'local:/vagrant'
          env.GIT_SHORT   = env.GIT_COMMIT.take(7)
          env.APP_VERSION = sh(script: 'jq -r .version backend/package.json', returnStdout: true).trim()
          env.IMAGE_TAG   = "${env.APP_VERSION}-${env.GIT_SHORT}"     // e.g. 1.0.0-a1b2c3d
          currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.IMAGE_TAG}"
        }
        echo "Commit ${env.GIT_COMMIT} -> image tag ${env.IMAGE_TAG}"
      }
    }

    stage('Backend tests') {
      steps {
        // Node runs in a throwaway container, as the jenkins user, so the VM needs no Node install
        sh '''
          docker run --rm -u "$(id -u):$(id -g)" \
            -e HOME=/tmp -e npm_config_cache=/tmp/.npm \
            -v "$WORKSPACE/backend:/app" -w /app node:22-alpine \
            sh -c "npm install --no-audit --no-fund && npm test"
        '''
      }
    }

    stage('Build backend image') {
      steps {
        sh '''
          docker build --pull \
            --build-arg APP_VERSION="$IMAGE_TAG" \
            --label org.opencontainers.image.revision="$GIT_COMMIT" \
            --label org.opencontainers.image.source="$GIT_URL" \
            -t "$BACKEND_IMAGE:$IMAGE_TAG" backend
        '''
      }
    }

    stage('Build frontend image') {
      steps {
        sh '''
          docker build --pull \
            --build-arg APP_VERSION="$IMAGE_TAG" \
            --label org.opencontainers.image.revision="$GIT_COMMIT" \
            --label org.opencontainers.image.source="$GIT_URL" \
            -t "$FRONTEND_IMAGE:$IMAGE_TAG" frontend
        '''
      }
    }

    stage('Image report') {
      steps {
        // Evidence for D2-01: size and runtime user. Fails the build if an image runs as root.
        sh '''
          : > image-report.txt
          for img in "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; do
            ref="$img:$IMAGE_TAG"
            user=$(docker image inspect "$ref" --format '{{.Config.User}}')
            size=$(docker image inspect "$ref" --format '{{.Size}}' | awk '{printf "%.1f MB", $1/1000000}')
            id=$(docker image inspect "$ref" --format '{{.Id}}')
            echo "$ref  user=$user  size=$size  id=$id" | tee -a image-report.txt
            if [ -z "$user" ] || [ "$user" = "root" ] || [ "$user" = "0" ]; then
              echo "FAIL: $ref runs as root"; exit 1
            fi
          done
        '''
        archiveArtifacts artifacts: 'image-report.txt', fingerprint: true
      }
    }

    stage('Trivy scan & gate') {
      steps {
        // Full report for every image, then a gate that fails on fixable vulnerabilities at GATE_SEVERITY
        sh '''
          mkdir -p reports "$HOME/.cache/trivy"
          trivy() {
            docker run --rm -u "$(id -u):$(id -g)" \
              --group-add "$(stat -c %g /var/run/docker.sock)" \
              -e HOME=/tmp \
              -v /var/run/docker.sock:/var/run/docker.sock \
              -v "$HOME/.cache/trivy:/cache" \
              -v "$WORKSPACE:/work" -w /work \
              "$TRIVY_IMAGE" "$@"
          }
          severity="${GATE_SEVERITY:-CRITICAL}"
          rc=0
          for img in "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; do
            ref="$img:$IMAGE_TAG"
            trivy image --cache-dir /cache --scanners vuln \
              --format json --output "reports/trivy-$img.json" "$ref"
            trivy convert --format table --output "reports/trivy-$img.txt" "reports/trivy-$img.json"
            if ! trivy image --cache-dir /cache --scanners vuln --skip-db-update \
                --ignore-unfixed --ignorefile .trivyignore \
                --severity "$severity" --exit-code 1 \
                --format table --output "reports/gate-$img.txt" "$ref"; then
              rc=1
              echo "GATE FAIL: $ref has fixable $severity vulnerabilities"
            fi
            cat "reports/gate-$img.txt"
          done
          exit $rc
        '''
      }
      post {
        always { archiveArtifacts artifacts: 'reports/**', allowEmptyArchive: true }
      }
    }
  }

  post {
    success { echo "Built ${env.BACKEND_IMAGE}:${env.IMAGE_TAG} and ${env.FRONTEND_IMAGE}:${env.IMAGE_TAG}" }
    always  {
      sh 'docker image prune -f || true'   // remove dangling layers only; tagged images stay
      cleanWs()
    }
  }
}