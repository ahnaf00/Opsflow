// Team Sirius - OpsFlow pipeline (Day 2: test + build + versioned images)
// Day 3 adds: Trivy gate, deploy to DEV and verify. Day 4: ECR push and PROD promotion.
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '20'))
  }
  triggers { pollSCM('H/2 * * * *') }   // no webhooks: Jenkins polls main
  environment {
    DOCKER_BUILDKIT = '1'
    BACKEND_IMAGE   = 'opsflow-backend'
    FRONTEND_IMAGE  = 'opsflow-frontend'
  }

  stages {
    stage('Checkout & version') {
      steps {
        checkout scm
        script {
          env.GIT_SHORT   = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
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
  }

  post {
    success { echo "Built ${env.BACKEND_IMAGE}:${env.IMAGE_TAG} and ${env.FRONTEND_IMAGE}:${env.IMAGE_TAG}" }
    always  {
      sh 'docker image prune -f || true'   // remove dangling layers only; tagged images stay
      cleanWs()
    }
  }
}
