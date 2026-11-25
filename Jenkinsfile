// Team Sirius - OpsFlow pipeline (runs from GitHub: job Definition = Pipeline script from SCM)
// Day 3: test, versioned images, Trivy gate, push to ECR.
// Next (#657288, #657289): Deploy DEV + Verify DEV go BEFORE Push to ECR (handbook 3.4).
pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '200'))   // run history is evidence (handbook 3.4)
  }
  triggers { pollSCM('H/2 * * * *') }   // no webhooks: Jenkins polls main
  parameters {
    string(name: 'GATE_SEVERITY', defaultValue: 'CRITICAL', description: 'Trivy severities that fail the build, e.g. CRITICAL or HIGH,CRITICAL')
  }
  environment {
    DOCKER_BUILDKIT = '1'
    BACKEND_IMAGE   = 'opsflow-backend'
    FRONTEND_IMAGE  = 'opsflow-frontend'
    TRIVY_IMAGE     = 'aquasec/trivy:0.76.2'
    AWSCLI_IMAGE    = 'amazon/aws-cli:2.22.0'  // AWS CLI as a container: nothing installed in the VM
    AWS_REGION      = 'us-east-2'              // Team Sirius region (AWS Usage Guidelines 3.1)
    ECR_PREFIX      = 'opsflow-sirius'         // ECR repos: opsflow-sirius-backend / -frontend (Guidelines 5.1)
  }

  stages {
    stage('Checkout & version') {
      steps {
        checkout scm
        script {
          env.GIT_SHORT   = sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()
          env.APP_VERSION = sh(script: 'jq -r .version backend/package.json', returnStdout: true).trim()
          env.IMAGE_TAG   = env.GIT_SHORT                       // short commit ID (DR-2, immutable in ECR)
          currentBuild.displayName = "#${env.BUILD_NUMBER} ${env.IMAGE_TAG} (v${env.APP_VERSION})"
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
            -v "$WORKSPACE/backend:/app" -w /app node:24-alpine \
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
            --label org.opencontainers.image.version="$APP_VERSION" \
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
            --label org.opencontainers.image.version="$APP_VERSION" \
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

    stage('Record build info') {
      steps {
        sh '''
          : > build-info.txt
          echo "commit=$GIT_COMMIT version=$APP_VERSION tag=$IMAGE_TAG build=$BUILD_NUMBER" | tee -a build-info.txt
          for img in "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; do
            ref="$img:$IMAGE_TAG"
            digest=$(docker image inspect "$ref" --format '{{.Id}}')
            echo "$ref digest=$digest" | tee -a build-info.txt
          done
        '''
        archiveArtifacts artifacts: 'build-info.txt', fingerprint: true
        script { currentBuild.description = "tag ${env.IMAGE_TAG}, version ${env.APP_VERSION}" }
      }
    }

    stage('Trivy scan & gate') {
      steps {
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

    stage('Push to ECR') {
      steps {
        // Pushes as IAM user nexora-sirius-ci; its key lives only in the Jenkins credential store (ID aws-ecr-push)
        withCredentials([usernamePassword(credentialsId: 'aws-ecr-push',
                         usernameVariable: 'AWS_ACCESS_KEY_ID',
                         passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
          sh '''
            set +x                                       # never trace commands that touch credentials
            export DOCKER_CONFIG="$WORKSPACE/.docker"    # ECR login stays in the workspace; cleanWs deletes it
            aws() {
              docker run --rm -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY \
                -e AWS_DEFAULT_REGION="$AWS_REGION" "$AWSCLI_IMAGE" "$@"
            }
            account=$(aws sts get-caller-identity --query Account --output text)
            registry="$account.dkr.ecr.$AWS_REGION.amazonaws.com"
            aws ecr get-login-password | docker login --username AWS --password-stdin "$registry"

            : > ecr-push.txt
            for comp in backend frontend; do
              src="opsflow-$comp:$IMAGE_TAG"
              repo="$ECR_PREFIX-$comp"
              dst="$registry/$repo:$IMAGE_TAG"
              # ECR tags are IMMUTABLE (terraform/ecr.tf): an existing tag is never pushed again
              if aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$IMAGE_TAG" >/dev/null 2>&1; then
                echo "$repo:$IMAGE_TAG already in ECR, not pushed again"
              else
                docker tag "$src" "$dst"
                docker push "$dst"
              fi
              digest=$(aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$IMAGE_TAG" \
                        --query 'imageDetails[0].imageDigest' --output text)
              echo "$repo:$IMAGE_TAG digest=$digest" | tee -a ecr-push.txt
            done
            docker logout "$registry"
          '''
        }
        archiveArtifacts artifacts: 'ecr-push.txt', fingerprint: true
      }
    }
  }

  post {
    success { echo "Built, scanned and pushed ${env.ECR_PREFIX}-backend:${env.IMAGE_TAG} and ${env.ECR_PREFIX}-frontend:${env.IMAGE_TAG}" }
    always  {
      sh 'docker image prune -f || true'   // remove dangling layers only; tagged images stay
      cleanWs()
    }
  }
}