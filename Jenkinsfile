// Team Ahnaf - OpsFlow pipeline (job Definition = Pipeline script from SCM, branch */main, Script Path: Jenkinsfile)
// Handbook 3.4: Checkout > Test > Build > Trivy > Deploy DEV + verify > Push same image to ECR
//               > manual approval with release tag v1.0.x > Deploy PROD + verify > release record.
// A failed PROD deploy or verify is rolled back automatically to the previous stable release (prodRollback).
// Not approved (Abort, or no answer in 30 min): the run ends green and the release stays in DEV.
// D5-02.3 Automatic rollback: a PROD release that fails to deploy or verify is rolled back to the
// previous stable release by Jenkins (rollback.sh on the node, over the DR-3 SSH path). The run stays FAILED.
def prodRollback(String reason) {
  withCredentials([sshUserPrivateKey(credentialsId: 'prod-ssh',
                   keyFileVariable: 'SSH_KEY', usernameVariable: 'SSH_USER')]) {
    withEnv(["ROLLBACK_REASON=${reason}"]) {
      sh '''
        set +x
        ssh_prod() {
          ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new \
              -o UserKnownHostsFile="$HOME/.ssh/known_hosts_prod" "$SSH_USER@$PROD_HOST" "$@"
        }
        detected=$(date +%s)
        started=$(cat prod-deploy-start.txt 2>/dev/null || echo "$detected")
        echo "$ROLLBACK_REASON for $RELEASE_TAG ($IMAGE_TAG): rolling PROD back to the previous stable release"
        if ssh_prod "cd ~/opsflow && bash scripts/prod/rollback.sh restore '$BUILD_NUMBER-$GIT_SHORT'" > rollback-node.txt 2>&1; then rc=0; else rc=$?; fi
        recovered=$(date +%s)
        {
          echo "bad_release=$RELEASE_TAG image_tag=$IMAGE_TAG commit=$GIT_COMMIT build=$BUILD_NUMBER url=$BUILD_URL"
          echo "reason=$ROLLBACK_REASON"
          echo "deploy_started=$(date -u -d @$started +%FT%TZ)"
          echo "failure_detected=$(date -u -d @$detected +%FT%TZ)   detection_time=$((detected - started))s"
          echo "--- rollback on the node"
          cat rollback-node.txt
          echo "recovered=$(date -u -d @$recovered +%FT%TZ)   rollback_time=$((recovered - detected))s   total_time=$((recovered - started))s"
          [ "$rc" = 0 ] && echo "RESULT: PROD back on the previous stable release" \
                        || echo "RESULT: ROLLBACK FAILED (exit $rc): follow the runbook rollback by hand"
        } | tee rollback-record.txt
      '''
    }
  }
  archiveArtifacts artifacts: 'rollback-record.txt', allowEmptyArchive: true
  currentBuild.description = "${env.RELEASE_TAG} (${env.IMAGE_TAG}) rejected: PROD rolled back to the previous release"
}

pipeline {
  agent any
  options {
    timestamps()
    disableConcurrentBuilds()
    buildDiscarder(logRotator(numToKeepStr: '200'))   // run history is evidence (handbook 3.4)
  }
  triggers { pollSCM('H/2 * * * *') }   // no webhooks: Jenkins polls main every 2 minutes
  parameters {
    string(name: 'GATE_SEVERITY', defaultValue: 'CRITICAL', description: 'Trivy severities that fail the build, e.g. CRITICAL or HIGH,CRITICAL')
  }
  environment {
    DOCKER_BUILDKIT = '1'
    KUBECONFIG      = '/var/lib/jenkins/.kube/config'   // DEV cluster (provisioning/jenkins.sh)
    BACKEND_IMAGE   = 'opsflow-backend'
    FRONTEND_IMAGE  = 'opsflow-frontend'
    TRIVY_IMAGE     = 'aquasec/trivy:0.76.2'
    AWSCLI_IMAGE    = 'amazon/aws-cli:2.22.0'  // AWS CLI as a container: nothing installed in the VM
    AWS_REGION      = 'ap-southeast-2'              // Team Ahnaf region (AWS Usage Guidelines 3.1)
    ECR_PREFIX      = 'opsflow-ahnaf'         // ECR repos: opsflow-ahnaf-backend / -frontend
  }

  stages {
    stage('Checkout & version') {
      steps {
        script {
          def scmVars     = checkout scm
          env.GIT_COMMIT  = scmVars.GIT_COMMIT
          env.GIT_URL     = scmVars.GIT_URL
          env.GIT_SHORT   = env.GIT_COMMIT.take(7)
          env.APP_VERSION = sh(script: 'jq -r .version backend/package.json', returnStdout: true).trim()
          env.IMAGE_TAG   = "${env.APP_VERSION}-${env.GIT_SHORT}"     // version + short commit SHA, e.g. 1.0.0-26f6edc
          env.PROMOTE     = 'false'
          // Written by scripts/practice/sync.sh after terraform apply; down.sh empties it. No PROD: DEV only.
          env.PROD_HOST   = sh(script: 'cat /etc/opsflow/prod-host 2>/dev/null || true', returnStdout: true).trim()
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
          : > reports/severity-summary.txt
          for img in "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; do
            ref="$img:$IMAGE_TAG"
            trivy image --cache-dir /cache --scanners vuln \
              --format json --output "reports/trivy-$img.json" "$ref"
            # Count per severity from the JSON, so a clean image still shows CRITICAL=0 HIGH=0 ...
            jq -r --arg ref "$ref" '[.Results[]?.Vulnerabilities[]?.Severity] as $s
              | "\\($ref): CRITICAL=\\([$s[]|select(.=="CRITICAL")]|length) HIGH=\\([$s[]|select(.=="HIGH")]|length) MEDIUM=\\([$s[]|select(.=="MEDIUM")]|length) LOW=\\([$s[]|select(.=="LOW")]|length) UNKNOWN=\\([$s[]|select(.=="UNKNOWN")]|length)"' \
              "reports/trivy-$img.json" | tee -a reports/severity-summary.txt
            trivy image --cache-dir /cache --scanners vuln --skip-db-update \
              --format table --output "reports/trivy-$img.txt" "$ref"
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

    stage('Deploy DEV') {
      steps {
        // The exact image just built and scanned: imported into K3s and applied with this tag
        sh '''
          if ! bash scripts/dev/deploy.sh "$IMAGE_TAG" > dev-deploy.txt 2>&1; then
            cat dev-deploy.txt; echo "DEV deploy failed"; exit 1
          fi
          cat dev-deploy.txt
        '''
        archiveArtifacts artifacts: 'dev-deploy.txt', fingerprint: true
      }
    }

    stage('Verify DEV') {
      steps {
        sh '''
          ns=opsflow-dev
          kubectl -n $ns rollout status deployment/opsflow-backend --timeout=120s
          kubectl -n $ns rollout status deployment/opsflow-frontend --timeout=120s
          for d in opsflow-backend opsflow-frontend; do
            img=$(kubectl -n $ns get deployment $d -o jsonpath='{.spec.template.spec.containers[0].image}')
            [ "$img" = "$d:$IMAGE_TAG" ] || { echo "DEV $d runs $img, expected $d:$IMAGE_TAG"; exit 1; }
          done
          ok=0
          for i in $(seq 1 24); do
            if curl -fsS http://127.0.0.1:30080/health/ready; then ok=1; break; fi
            sleep 5
          done
          echo
          [ "$ok" = 1 ] || { echo "DEV not ready"; exit 1; }
          curl -fsS http://127.0.0.1:30080/api/version | tee dev-version.txt; echo
          grep -q "$IMAGE_TAG" dev-version.txt || { echo "DEV does not report version $IMAGE_TAG"; exit 1; }
          curl -fsS http://127.0.0.1:30080/api/products > /dev/null && echo "DEV smoke test: products API OK"
          # Image IDs DEV is running: evidence for the DEV vs PROD digest comparison
          kubectl -n $ns get pods \
            -o custom-columns='POD:.metadata.name,IMAGE:.spec.containers[0].image,IMAGE_ID:.status.containerStatuses[0].imageID' \
            | grep -E 'POD|opsflow-(backend|frontend)' | tee dev-images.txt
        '''
        archiveArtifacts artifacts: 'dev-version.txt, dev-images.txt', fingerprint: true
      }
    }

    stage('Push to ECR') {
      when { expression { env.PROD_HOST && env.PROD_HOST != '127.0.0.1' } }   // ECR and PROD exist
      steps {
        // Pushes as IAM user nexora-ahnaf-ci; its key lives only in the Jenkins credential store (ID aws-ecr-push)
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
              # config digest = the Docker image ID that DEV runs: proves DEV and ECR hold the same image
              config=$(aws ecr batch-get-image --repository-name "$repo" --image-ids imageTag="$IMAGE_TAG" \
                        --query 'images[0].imageManifest' --output text | jq -r '.config.digest // "none"')
              echo "$repo:$IMAGE_TAG digest=$digest config=$config" | tee -a ecr-push.txt
            done
            docker logout "$registry"
          '''
        }
        archiveArtifacts artifacts: 'ecr-push.txt', fingerprint: true
      }
    }

    stage('Approve PROD') {
      when { expression { env.PROD_HOST && env.PROD_HOST != '127.0.0.1' } }
      steps {
        script {
          // Manual approval (handbook 3.4). Abort, or no answer in 30 min: stays in DEV, the run is still green.
          try {
            timeout(time: 30, unit: 'MINUTES') {
              def answer = input(
                message: "Promote ${env.IMAGE_TAG} to PROD? Push the Git release tag on commit ${env.GIT_SHORT} first.",
                ok: 'Promote to PROD',
                submitterParameter: 'APPROVER',
                parameters: [string(name: 'RELEASE_TAG', defaultValue: 'v1.0.3', description: 'Git release tag v1.0.x on this commit')])
              env.RELEASE_TAG = answer.RELEASE_TAG.trim()
              env.APPROVER    = answer.APPROVER
              env.PROMOTE     = 'true'
            }
          } catch (err) {
            env.PROMOTE = 'false'
            echo "Not approved: ${env.IMAGE_TAG} stays in DEV (it is in ECR and a later run can promote a newer commit)."
            currentBuild.description = "${env.IMAGE_TAG}: DEV only, not promoted"
          }
        }
      }
    }

    stage('Check release tag') {
      when { expression { env.PROMOTE == 'true' } }
      steps {
        // The release tag must exist in GitHub and point at the commit this run built and validated in DEV
        withCredentials([sshUserPrivateKey(credentialsId: 'github-deploy-key', keyFileVariable: 'GH_KEY')]) {
          sh '''
            set +x
            echo "$RELEASE_TAG" | grep -Eq '^v1\\.0\\.[0-9]+$' || { echo "Release tag must look like v1.0.x (got: $RELEASE_TAG)"; exit 1; }
            mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
            export GIT_SSH_COMMAND="ssh -i '$GH_KEY' -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$HOME/.ssh/known_hosts_github"
            refs=$(git ls-remote "$GIT_URL" "refs/tags/$RELEASE_TAG" "refs/tags/$RELEASE_TAG^{}")
            tagged=$(echo "$refs" | grep -F '^{}' | cut -f1)                 # annotated tag: the commit it points to
            [ -n "$tagged" ] || tagged=$(echo "$refs" | head -n1 | cut -f1)  # lightweight tag
            [ -n "$tagged" ] || { echo "Tag $RELEASE_TAG not found in GitHub. Push it on $GIT_SHORT and run again."; exit 1; }
            [ "$tagged" = "$GIT_COMMIT" ] || { echo "Tag $RELEASE_TAG is on $tagged, not on this build's commit $GIT_COMMIT"; exit 1; }
            echo "Release tag $RELEASE_TAG -> $GIT_COMMIT, approved by $APPROVER"
          '''
        }
      }
    }

    stage('Tag release in ECR') {
      when { expression { env.PROMOTE == 'true' } }
      steps {
        // Adds v1.0.x to the SAME image manifest in ECR: same digest, nothing rebuilt or pushed again
        withCredentials([usernamePassword(credentialsId: 'aws-ecr-push',
                         usernameVariable: 'AWS_ACCESS_KEY_ID',
                         passwordVariable: 'AWS_SECRET_ACCESS_KEY')]) {
          sh '''
            set +x
            aws() {
              docker run --rm -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY \
                -e AWS_DEFAULT_REGION="$AWS_REGION" "$AWSCLI_IMAGE" "$@"
            }
            for comp in backend frontend; do
              repo="$ECR_PREFIX-$comp"
              if aws ecr describe-images --repository-name "$repo" --image-ids imageTag="$RELEASE_TAG" >/dev/null 2>&1; then
                echo "$repo:$RELEASE_TAG already exists, left as is"; continue
              fi
              manifest=$(aws ecr batch-get-image --repository-name "$repo" --image-ids imageTag="$IMAGE_TAG" \
                          --query 'images[0].imageManifest' --output text)
              mtype=$(aws ecr batch-get-image --repository-name "$repo" --image-ids imageTag="$IMAGE_TAG" \
                          --query 'images[0].imageManifestMediaType' --output text)
              aws ecr put-image --repository-name "$repo" --image-tag "$RELEASE_TAG" \
                --image-manifest "$manifest" --image-manifest-media-type "$mtype" >/dev/null
              echo "$repo: $RELEASE_TAG added to the $IMAGE_TAG image"
            done
          '''
        }
      }
    }

    stage('Deploy PROD') {
      when { expression { env.PROMOTE == 'true' } }
      steps {
        // DR-3: Jenkins reaches PROD only by SSH (port 22, office /32 only) with its own key, credential ID prod-ssh.
        // kubectl runs on the node itself, so the Kubernetes API (6443) is never opened.
        withCredentials([sshUserPrivateKey(credentialsId: 'prod-ssh',
                         keyFileVariable: 'SSH_KEY', usernameVariable: 'SSH_USER')]) {
          sh '''
            set +x
            mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
            ssh_prod() {
              ssh -i "$SSH_KEY" -o StrictHostKeyChecking=accept-new \
                  -o UserKnownHostsFile="$HOME/.ssh/known_hosts_prod" "$SSH_USER@$PROD_HOST" "$@"
            }
            # Send only what the node needs: PROD manifests, scripts and the schema/seed SQL
            tar czf - k8s/prod scripts/prod scripts/dev/create-secrets.sh scripts/dev/create-initdb-configmap.sh \
                      scripts/dev/persistence-test.sh database \
              | ssh_prod 'rm -rf ~/opsflow && mkdir -p ~/opsflow && tar xzf - -C ~/opsflow'
            # Remember the current stable release, so a failed deploy can be rolled back (rollback.sh)
            ssh_prod "cd ~/opsflow && bash scripts/prod/rollback.sh save '$BUILD_NUMBER-$GIT_SHORT'"
            date +%s > prod-deploy-start.txt
            # Deploy the exact tag that passed DEV and is in ECR (MySQL is set up by scripts/prod/bootstrap-node.sh and not touched)
            if ! ssh_prod "cd ~/opsflow && bash scripts/prod/deploy.sh '$IMAGE_TAG'" > prod-deploy.txt 2>&1; then
              cat prod-deploy.txt; echo "PROD deploy failed"; exit 1
            fi
            cat prod-deploy.txt
          '''
        }
        archiveArtifacts artifacts: 'prod-deploy.txt', fingerprint: true
      }
      post {
        failure { script { prodRollback('Deploy PROD failed') } }
      }
    }

    stage('Verify PROD') {
      when { expression { env.PROMOTE == 'true' } }
      steps {
        // Jenkins is on the office network, which the security group allows on 30080
        sh '''
          ok=0
          for i in $(seq 1 24); do
            if curl -fsS "http://$PROD_HOST:30080/health/ready"; then ok=1; break; fi
            sleep 5
          done
          echo
          [ "$ok" = 1 ] || { echo "PROD not ready"; exit 1; }
          curl -fsS "http://$PROD_HOST:30080/api/version" | tee prod-version.txt; echo
          grep -q "$IMAGE_TAG" prod-version.txt || { echo "PROD does not report version $IMAGE_TAG"; exit 1; }
          curl -fsS "http://$PROD_HOST:30080/api/products" > /dev/null && echo "PROD smoke test: products API OK"

          # Release record: tag, commit, approver, run, and the built / ECR / DEV / PROD digests side by side
          {
            echo "release=$RELEASE_TAG image_tag=$IMAGE_TAG commit=$GIT_COMMIT approver=$APPROVER build=$BUILD_NUMBER url=$BUILD_URL"
            echo "--- built (local image IDs, the images DEV runs)"; grep 'digest=' build-info.txt
            echo "--- ECR";       cat ecr-push.txt
            echo "--- DEV pods";  cat dev-images.txt
            echo "--- PROD pods"; grep -E "$ECR_PREFIX-(backend|frontend)@sha256" prod-deploy.txt || true
            echo "--- checks"
          } > release-record.txt
          for comp in backend frontend; do
            line=$(grep "$ECR_PREFIX-$comp:$IMAGE_TAG " ecr-push.txt)
            ecr=$(echo "$line" | sed -n 's/.* digest=\\([^ ]*\\).*/\\1/p')
            cfg=$(echo "$line" | sed -n 's/.* config=\\([^ ]*\\).*/\\1/p')
            built=$(grep "opsflow-$comp:$IMAGE_TAG " build-info.txt | sed 's/.*digest=//')
            # PROD pulled from ECR: its image ID must contain the ECR digest
            if grep -q "$ECR_PREFIX-$comp@$ecr" prod-deploy.txt; then
              echo "PROD MATCH $comp: PROD runs ECR digest $ecr"
            else
              echo "PROD MISMATCH $comp: ECR digest $ecr not found in PROD image IDs"
            fi
            # DEV ran the local build: same image as ECR (Docker image ID = ECR config digest, or = manifest digest)
            if [ "$built" = "$cfg" ] || [ "$built" = "$ecr" ]; then
              echo "DEV MATCH $comp: image $built in DEV = ECR $ecr"
            else
              echo "DEV CHECK $comp: built $built, ECR config $cfg, ECR digest $ecr (compare by hand)"
            fi
          done >> release-record.txt
          cat release-record.txt
          if grep -q 'PROD MISMATCH' release-record.txt; then exit 1; fi
        '''
        archiveArtifacts artifacts: 'prod-version.txt, release-record.txt', fingerprint: true
        script { currentBuild.description = "${env.RELEASE_TAG} = ${env.IMAGE_TAG} live in PROD (approved by ${env.APPROVER})" }
      }
      post {
        failure { script { prodRollback('Verify PROD failed') } }
      }
    }
  }

  post {
    success { echo "Done: ${env.IMAGE_TAG} " + (env.PROMOTE == 'true' ? "released to PROD as ${env.RELEASE_TAG}" : "in DEV and ECR, not promoted to PROD") }
    always  {
      sh 'docker image prune -f || true'   // remove dangling layers only; tagged images stay
      cleanWs()
    }
  }
}