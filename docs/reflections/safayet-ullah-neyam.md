# Reflection: Safayet Ullah Neyam

**Project:** Nexora OpsFlow v1.0 

**Team:** T05 Sirius 

**Role:** AWS infrastructure, CI/CD, secret management 

**Week:** 23 to 27 Nov 2026

## 1. What I Owned

I've set up the repository and our GitHub Flow rules, built Jenkins as code using a read-only deploy key and incremented the Jenkinsfile from the primary test issue (and build) to one pipeline: tests, Trivy gate, deploy and verify DEV, push to ECR, approval with a release tag, deploy and verify PROD. I also deployed the PROD application and MySQL on EC2, provided the PROD (DR-3) with an SSH path for Jenkins and worked on backup and restore stuff.

## 2. The Hardest Problem and How I Diagnosed it

Changes to PROD releases was the hardest bit – making them safe, not possible. On Friday morning we did a build on the 34de97b run, but the release tag v1.0.0 was on f7c6e01. My initial suspicion was on the pipeline. When reading the "Check release tag" log, it appeared to be behaving exactly as designed, namely, not to promote a commit that the tag was not set to. That turned my question into “what does a release need to prove”. I left v1.0.0 as it was and applied a new tag to the new commit. A very poor second release. Created PROD-only readiness bug (v1.0.2) and implemented an automatic rollback: Jenkins preserves stable revisions prior to deploy, and redeploys the stable revisions if any deploy/verify fails. This was the 2008 test run 33 that proved it, failure not found until s=328, rollback to s=29 in 9 s, no outage, as failure continues to be addressed by the old pods.

## 3. What Went Well

The ease of trust and explainability of this DEV-To-PROD was achieved building the image once, then repeating the digest promotion process.The path was simplified by building a single image, then going to the PROMOTE step of the digest process. We could find out what changes were made in every branch with each ticket.

## 4. What I Would Do Differently

I took the easy options, and will end up having to slow down a rebuild: docker MySQL and hard coded Secrets. Had extended a local Jenkinsfile for some time prior to transitioning to SCM, and some work (such as monitoring and resilience documents) has arrived since the freeze. I wouldn't schedule the final day based on the frost, I would schedule the frost based on the final day.

## 5. What I Learned

If there are readiness probes having `maxUnavailable: 0`, a bad release can simply evoke no reaction. When the pipeline check fails it is typically your pipeline shield. The worst case for RPO is determined by the location of the data: when it's on disk with MySQL on the node, the last hourly backup is the worst case.

## 6. Next Step for the Platform

I would move mySQL to its own volume on EBS, and write an automated model to rebuild the node after loss, when MySQL is intact, so the loss doesn't result in 25 mins of downtime vested for 10 mins of downtime.